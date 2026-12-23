import SwiftUI

/// The 3D canvas surface: OrcaSlicer's canvas background colour.
///
/// It fills what it is given, and its content stacks from the top start, as
/// in Compose's Box; a child takes its place with a frame, such as
/// `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)`.
public struct OrcaCanvas<Content: View>: View {
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.colors.canvas, ignoresSafeAreaEdges: [])
    }
}

/// The toolbar floating at the top of the canvas (add, arrange, orient, gizmos, ...).
/// OrcaSlicer shrinks its icons until every toolbar fits the canvas; on a
/// phone that would leave icons too small to touch, so the row scrolls instead.
public struct OrcaCanvasToolbar<Content: View>: View {
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        // As wide as the tools, and scrolling once they do not fit.
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) {
                row
            }
        }
        .orcaSurface(theme.colors.canvasPanel, in: theme.shapes.canvasPanel, elevation: 2)
        // iOS: SwiftUI gave the tools of a toolbar that comes and goes (the plates' strip, the
        // IDEX mode's icon) the frame of the whole page, which VoiceOver touches the middle of.
        .accessibilityElement(children: .contain)
    }

    private var row: some View {
        HStack(spacing: 0) {
            content
        }
        .padding(.horizontal, 4)
    }
}

/// A toolbar over a wide canvas, in a row as OrcaSlicer's main toolbar
/// (GLCanvas3D::_render_main_toolbar()) or in a column as its gizmos stand
/// without BBS_TOOLBAR_ON_TOP (GLGizmosManager::get_scaled_total_height()).
/// OrcaSlicer scales its toolbar icons down until the toolbars fit the
/// canvas's width, or its height for the gizmos' column
/// (GLCanvas3D::_check_and_update_toolbar_icon_scale()); here the tools shrink
/// to the room the toolbar has, down to a size a finger still hits, and below
/// that it scrolls.
public struct OrcaFittedCanvasToolbar<Content: View>: View {
    private let vertical: Bool
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    public init(vertical: Bool, @ViewBuilder content: () -> Content) {
        self.vertical = vertical
        self.content = content()
    }

    public var body: some View {
        // The tools at the size that fills the room, or, once even the least
        // size does not fit, at that size and scrolling.
        ViewThatFits(in: vertical ? .vertical : .horizontal) {
            tools
            ScrollView(vertical ? .vertical : .horizontal, showsIndicators: false) {
                tools
            }
        }
        .orcaSurface(theme.colors.canvasPanel, in: theme.shapes.canvasPanel, elevation: 2)
    }

    private var tools: some View {
        FittedToolsLayout(
            vertical: vertical,
            separatorLength: theme.dimensions.iconLarge / 2,
            fullSize: theme.dimensions.minimumTouchTarget
        ) {
            content
        }
        .environment(\.fittedCanvasToolbar, true)
        .padding(vertical ? .vertical : .horizontal, toolbarPadding)
    }
}

extension EnvironmentValues {
    /// The tools stand in an OrcaFittedCanvasToolbar, which gives each its size.
    @Entry fileprivate var fittedCanvasToolbar = false
}

/// The least size of a tool of OrcaFittedCanvasToolbar before it scrolls.
private let minimumFittedToolSize: CGFloat = 40

private let toolbarPadding: CGFloat = 4

/// Marks OrcaCanvasToolbarSeparator, which OrcaFittedCanvasToolbar sizes as a separator.
private struct CanvasToolbarSeparatorKey: LayoutValueKey {
    static let defaultValue = false
}

/// The Android version's Layout of OrcaFittedCanvasToolbar: the tools in a row
/// or a column at one size, the room along it shared out among them after the
/// separators, between the least size and the full touch target. Without a
/// room, as ViewThatFits measures it and as a scroll view gives it, the tools
/// take the least size.
private struct FittedToolsLayout: Layout {
    let vertical: Bool
    let separatorLength: CGFloat
    let fullSize: CGFloat

    private func toolSize(_ room: CGFloat?, _ subviews: Subviews) -> CGFloat {
        let separators = subviews.filter { $0[CanvasToolbarSeparatorKey.self] }.count
        let tools = subviews.count - separators
        guard let room, room.isFinite else { return minimumFittedToolSize }
        let fitted = tools == 0 ? fullSize : ((room - CGFloat(separators) * separatorLength) / CGFloat(tools)).rounded(.down)
        return min(max(fitted, minimumFittedToolSize), fullSize)
    }

    private func length(_ subview: LayoutSubview, _ size: CGFloat) -> CGFloat {
        subview[CanvasToolbarSeparatorKey.self] ? separatorLength : size
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = toolSize(vertical ? proposal.height : proposal.width, subviews)
        let total = subviews.reduce(0) { $0 + length($1, size) }
        return vertical ? CGSize(width: size, height: total) : CGSize(width: total, height: size)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = toolSize(vertical ? proposal.height : proposal.width, subviews)
        var at = vertical ? bounds.minY : bounds.minX
        for subview in subviews {
            let along = length(subview, size)
            if vertical {
                subview.place(at: CGPoint(x: bounds.minX, y: at), anchor: .topLeading, proposal: ProposedViewSize(width: size, height: along))
            } else {
                subview.place(at: CGPoint(x: at, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: along, height: size))
            }
            at += along
        }
    }
}

/// A tool of OrcaCanvasToolbar. OrcaSlicer draws toolbar icons in one colour
/// and the active gizmo's icon, `selected`, in the icon's own colours
/// (GLTexture::load_from_svg_files_as_sprites_array).
public struct OrcaCanvasTool: View {
    private let icon: OrcaIconName
    private let contentDescription: String
    private let onClick: () -> Void
    private let enabled: Bool
    private let selected: Bool
    @Environment(\.orcaTheme) private var theme
    @Environment(\.fittedCanvasToolbar) private var fitted

    public init(
        _ icon: OrcaIconName,
        contentDescription: String,
        onClick: @escaping () -> Void,
        enabled: Bool = true,
        selected: Bool = false
    ) {
        self.icon = icon
        self.contentDescription = contentDescription
        self.onClick = onClick
        self.enabled = enabled
        self.selected = selected
    }

    public var body: some View {
        let colors = theme.colors
        let tint: Color? = if !enabled { colors.textDisabledOnBox } else if selected { nil } else { colors.onCanvasPanel }
        // Material's IconButton: a 40 point button in the minimum touch target,
        // or the size OrcaFittedCanvasToolbar gives it, which ripples in its circle.
        Button(action: onClick) {
            if fitted {
                OrcaIconView(icon, tint: tint, size: theme.dimensions.iconLarge)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .indication(in: Circle())
            } else {
                OrcaIconView(icon, tint: tint, size: theme.dimensions.iconLarge)
                    .frame(width: 40, height: 40)
                    .indication(in: Circle())
                    .orcaMinimumTouchTarget()
            }
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .accessibilityLabel(contentDescription)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A separator of OrcaSlicer's toolbars: seperator.svg, half an icon wide, in the toolbar colour.
/// OrcaFittedCanvasToolbar gives it the tools' size across and half an icon along.
public struct OrcaCanvasToolbarSeparator: View {
    @Environment(\.orcaTheme) private var theme
    @Environment(\.fittedCanvasToolbar) private var fitted

    public init() {}

    public var body: some View {
        OrcaIcon.image(.seperator)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: fitted ? nil : theme.dimensions.iconLarge / 2, height: fitted ? nil : theme.dimensions.iconLarge * 2)
            .frame(maxWidth: fitted ? .infinity : nil, maxHeight: fitted ? .infinity : nil)
            .foregroundStyle(theme.colors.onCanvasPanel)
            .accessibilityHidden(true)
            .layoutValue(key: CanvasToolbarSeparatorKey.self, value: true)
    }
}

/// The window a gizmo opens under the toolbar (GLGizmoBase::on_render_input_window),
/// as OrcaSlicer's ImGui toolbar style draws it.
public struct OrcaGizmoPanel<Content: View>: View {
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        // ImGuiWindowFlags_AlwaysAutoResize: as wide as the content, whose long lines
        // wrap on a wide canvas at about the width they wrap at on a phone.
        WidthAtMost(maxWidth: gizmoPanelMaxWidth) {
            IntrinsicWidthColumn {
                content
            }
            .padding(12)
            .orcaSurface(theme.colors.canvasPanel, in: theme.shapes.canvasPanel, elevation: 2)
        }
    }
}

/// The widest a gizmo's window gets on a wide canvas.
private let gizmoPanelMaxWidth: CGFloat = 440

/// Compose's Column(Modifier.width(IntrinsicSize.Max)): as wide as its widest
/// child would be, a width the children then fill or not, from the top start.
private struct IntrinsicWidthColumn: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = min(widest, proposal.width ?? .infinity)
        let height = subviews.reduce(0) { $0 + $1.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for subview in subviews {
            let height = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height
        }
    }
}

/// Round canvas buttons of OrcaSlicer's bottom-left corner (menu, zoom):
/// ImGui::ImageButton3() draws the button's own 36 x 36 image, circle and all,
/// in its light or dark variant.
public struct OrcaCanvasRoundButton: View {
    private let icon: OrcaIconName
    private let contentDescription: String
    private let onClick: () -> Void
    private let onLongClick: (() -> Void)?
    /// combinedClickable's press, which the long press's own gesture reports.
    @State private var pressed = false

    public init(
        _ icon: OrcaIconName,
        contentDescription: String,
        onClick: @escaping () -> Void,
        /// What the desktop's right click on the icon does, as a long press.
        onLongClick: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.contentDescription = contentDescription
        self.onClick = onClick
        self.onLongClick = onLongClick
    }

    public var body: some View {
        if let onLongClick {
            OrcaIconView(icon, size: 36)
                .clipShape(Circle())
                .indication(in: Circle(), pressed: pressed)
                .orcaMinimumTouchTarget()
                .contentShape(Rectangle())
                .onTapGesture(perform: onClick)
                .onLongPressGesture(perform: onLongClick, onPressingChanged: { pressed = $0 })
                .accessibilityElement()
                .accessibilityLabel(contentDescription)
                .accessibilityAddTraits(.isButton)
        } else {
            Button(action: onClick) {
                OrcaIconView(icon, size: 36)
                    .clipShape(Circle())
                    .indication(in: Circle())
                    .orcaMinimumTouchTarget()
            }
            .buttonStyle(.orcaPlain)
            .accessibilityLabel(contentDescription)
        }
    }
}

/// How OrcaSlicer's NotificationManager draws a notification of a level.
public enum OrcaNotificationLevel: Hashable, Sendable, CaseIterable {
    /// The canvas panel with the accent bar on the left.
    case regular

    /// WarningNotificationLevel: the canvas panel with the bar in OrcaSlicer's warning colour.
    case warning

    /// SeriousWarningNotificationLevel: white text on OrcaSlicer's warning colour.
    case seriousWarning

    /// ErrorNotificationLevel: white text on OrcaSlicer's error colour.
    case error
}

extension EnvironmentValues {
    /// LocalNotificationLevel: the level of the notification around a text.
    @Entry fileprivate var notificationLevel: OrcaNotificationLevel = .regular

    /// LocalNotificationTextLines: whether the texts below tell the notification
    /// around them where their lines end (NotificationTextLines); false outside one.
    @Entry fileprivate var notificationTextLines = false
}

// NotificationManager::PopNotification::m_ErrorColor, m_WarnColor and m_HyperTextColor; the error's link colour.
private let notificationErrorColor = Color(0xFFE1_4747)
private let notificationWarningColor = Color(0xFFF5_9B16)
private let notificationLinkColor = Color(.sRGB, red: 0, green: 0.588, blue: 0.533)
private let notificationErrorLinkColor = Color(135, 43, 43)
private let notificationSeriousWarningLinkColor = Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 0.4)

/// What a notification's close and minimize buttons tell VoiceOver, and its "More", in the app's language.
public struct OrcaNotificationLabels: Hashable, Sendable {
    public var close: String
    public var more: String
    public var minimize: String

    public init(close: String = "Close", more: String = "More", minimize: String = "Minimize") {
        self.close = close
        self.more = more
        self.minimize = minimize
    }
}

extension EnvironmentValues {
    /// The labels of every notification below; the app provides them in its
    /// language. LocalOrcaNotificationLabels in the Android version.
    @Entry public var orcaNotificationLabels = OrcaNotificationLabels()
}

/// OrcaSlicer's canvas notification, as the object information and slicing
/// progress in the bottom-right corner (NotificationManager::PopNotification).
/// `onClose` is its close button (render_close_button()); none without it, as
/// a job's progress shows its Cancel instead. A text of more than six lines
/// shows its first two, the second ending in "..More", which shows it whole
/// (init(), render_text()); `multiline` true shows it whole from the start, as
/// set_Multiline(true) does. Shown whole, a text of more than three lines can
/// be minimized to its first two again (render_minimize_button()), except on
/// an error or a serious warning, which OrcaSlicer draws as block
/// notifications without that button. Lines count in the height of "A" in the
/// notification's text, as CalcTextSize("A") does; `collapsible` false keeps a
/// notification that draws itself, as the slicing progress, whole.
public struct OrcaNotification<Action: View, Content: View>: View {
    private let level: OrcaNotificationLevel
    private let onClose: (() -> Void)?
    private let multiline: Bool?
    private let collapsible: Bool
    private let action: Action?
    private let content: Content
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaNotificationLabels) private var labels
    // The height of "A" and of the whole text in the last layout, which give
    // m_lines_count; m_multiline as init() set it, and as "More" and the
    // minimize button set it.
    @State private var lineHeight: CGFloat = 0
    @State private var contentHeight: CGFloat?
    @State private var initialMultiline: Bool?
    @State private var userMultiline: Bool?
    /// The width of the collapsed text's ".." and "More".
    @State private var moreWidth: CGFloat = 0

    public init(
        level: OrcaNotificationLevel = .regular,
        onClose: (() -> Void)? = nil,
        multiline: Bool? = nil,
        collapsible: Bool = true,
        @ViewBuilder action: () -> Action,
        @ViewBuilder content: () -> Content
    ) {
        self.level = level
        self.onClose = onClose
        self.multiline = multiline
        self.collapsible = collapsible
        self.action = action()
        self.content = content()
    }

    /// m_lines_count of the last layout.
    private var lines: Int {
        guard lineHeight > 0, let contentHeight else { return 0 }
        return (contentHeight / lineHeight).roundToInt()
    }

    private func whole(_ count: Int) -> Bool {
        userMultiline ?? initialMultiline ?? multiline ?? (count <= maxWholeLines)
    }

    public var body: some View {
        let colors = theme.colors
        let block = level == .error || level == .seriousWarning
        let background: Color = switch level {
        case .error: notificationErrorColor
        case .seriousWarning: notificationWarningColor
        default: colors.canvasPanel
        }
        let bar: Color = switch level {
        case .error: notificationErrorColor
        case .warning, .seriousWarning: notificationWarningColor
        case .regular: colors.accent
        }
        let lines = lines
        let collapsed = collapsible && lines > collapsedLines && !whole(lines)
        let minimizable = collapsible && !block && lines > minimizableLines && whole(lines)
        WidthAtMost(maxWidth: 360) {
            HStack(spacing: 0) {
                bar
                    .frame(width: 4)
                    .frame(maxHeight: .infinity)
                NotificationLines(collapsible: collapsible, whole: userMultiline ?? initialMultiline ?? multiline) {
                    Text(verbatim: "A")
                        .font(theme.typography.body13)
                        .hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                            lineHeight = $0
                            measured()
                        }
                    VStack(alignment: .leading, spacing: 0) {
                        content
                    }
                    .environment(\.notificationTextLines, true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        contentHeight = $0
                        measured()
                    }
                }
                .clipped()
                .overlayPreferenceValue(NotificationTextLayoutKey.self) { layouts in
                    if collapsed {
                        // render_text(): the second line ends in ".." and the "More" hypertext, right
                        // after its text, which a line too full to leave room for them loses
                        // whole characters of.
                        GeometryReader { proxy in
                            let textLines = NotificationTextLines(layouts, proxy)
                            let limit = textLines.width - moreWidth
                            let end = textLines.endAt(CGFloat(collapsedLines) * lineHeight - lineHeight / 2, limit: limit) ?? limit
                            // The text lines' layouts are the content's own, not the ".."'s: it stands outside it.
                            HStack(spacing: 0) {
                                OrcaNotificationText("..")
                                Button { userMultiline = true } label: {
                                    Text(labels.more)
                                        .font(theme.typography.body13)
                                        .underline()
                                        .foregroundStyle(notificationLinkColor(level))
                                }
                                .buttonStyle(.clickable(in: theme.shapes.control))
                            }
                            .background(background)
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { moreWidth = $0 }
                            .offset(x: min(max(end, 0), max(limit, 0)))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .environment(\.notificationLevel, level)
                if action != nil || onClose != nil || minimizable {
                    VStack(alignment: .trailing, spacing: 0) {
                        HStack(alignment: .top, spacing: 0) {
                            if let action {
                                action
                            }
                            if let onClose {
                                OrcaIconButton(
                                    block ? .blockNotificationClose : .notificationClose,
                                    contentDescription: labels.close,
                                    onClick: onClose,
                                    tint: nil
                                )
                            }
                        }
                        if minimizable {
                            Spacer(minLength: 0)
                            OrcaIconButton(
                                .notificationMinimalize,
                                contentDescription: labels.minimize,
                                onClick: { userMultiline = false },
                                tint: nil
                            )
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.trailing, 4)
                    .padding(.vertical, 2)
                }
            }
            // Height(IntrinsicSize.Min): the bar and the buttons as tall as the text.
            .fixedSize(horizontal: false, vertical: true)
            .orcaSurface(background, in: theme.shapes.canvasPanel, elevation: 2)
        }
    }

    /// onSizeChanged: init() decides once whether the text shows whole.
    private func measured() {
        guard lineHeight > 0, contentHeight != nil, initialMultiline == nil else { return }
        initialMultiline = multiline ?? (lines <= maxWholeLines)
    }
}

extension OrcaNotification where Action == EmptyView {
    public init(
        level: OrcaNotificationLevel = .regular,
        onClose: (() -> Void)? = nil,
        multiline: Bool? = nil,
        collapsible: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.level = level
        self.onClose = onClose
        self.multiline = multiline
        self.collapsible = collapsible
        self.action = nil
        self.content = content()
    }
}

/// The notification's text, measured whole and shown to its first lines while
/// it is collapsed: Modifier.layout in the Android version. The first subview
/// is the hidden "A" whose height is a line, the second the text.
private struct NotificationLines: Layout {
    let collapsible: Bool
    /// userMultiline ?: initialMultiline ?: multiline.
    let whole: Bool?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let lineHeight = subviews[0].sizeThatFits(.unspecified).height
        let size = subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        guard lineHeight > 0 else { return size }
        let count = (size.height / lineHeight).roundToInt()
        let shown = !collapsible || count <= collapsedLines || (whole ?? (count <= maxWholeLines))
        let height = shown ? size.height : min(size.height, CGFloat(collapsedLines) * lineHeight)
        return CGSize(width: size.width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
        subviews[1].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// Where the text lines of a notification end, as its texts lay them out, so the
/// ".." of a collapsed one follows the last word of its second line.
///
/// iOS: the texts hand their layouts up as a preference (NotificationTextLayoutKey),
/// which the notification reads where it draws the "..", rather than into a
/// state that the texts set and remove as they come and go.
private struct NotificationTextLines {
    /// The texts' layouts, each with where its text stands in the notification's text.
    let layouts: [(position: CGPoint, layout: NotificationTextLayout)]
    let width: CGFloat

    /// The layouts as `proxy`, over the notification's text, places them.
    init(_ layouts: [NotificationTextLayout], _ proxy: GeometryProxy) {
        self.layouts = layouts.map { (proxy[$0.origin], $0) }
        self.width = proxy.size.width
    }

    /// Where the line about `y` from the top of the text ends, or, when it runs past
    /// `limit`, where its last character that ends before `limit` does; nil where no text is.
    func endAt(_ y: CGFloat, limit: CGFloat) -> CGFloat? {
        layouts.lazy.compactMap { position, text -> CGFloat? in
            let inText = y - position.y
            guard inText >= 0, inText <= text.height, let line = text.line(at: inText) else { return nil }
            let right = position.x + text.right(of: line)
            if right <= limit { return right }
            // getOffsetForPosition(), stepped back while the character there starts past limit:
            // the end of the last whole character before limit, where the next one starts.
            let starts = text.glyphs(of: line).map { position.x + $0.bounds.minX }
            return starts.filter { $0 <= limit }.max() ?? position.x + line.typographicBounds.origin.x
        }.first
    }
}

/// The layout of a notification's text, as SwiftUI laid it out (onTextLayout),
/// with where it stands (onPlaced) and its height.
private struct NotificationTextLayout {
    let origin: Anchor<CGPoint>
    let layout: Text.Layout
    let height: CGFloat
    let text: String

    /// getLineForVerticalPosition(): the line `y` from the top of the text falls on.
    func line(at y: CGFloat) -> Text.Layout.Line? {
        layout.last { $0.typographicBounds.rect.minY <= y } ?? layout.first
    }

    /// getLineRight(): where the line ends, its trailing spaces left out.
    func right(of line: Text.Layout.Line) -> CGFloat {
        let ends = glyphs(of: line).filter { !$0.whitespace }.map(\.bounds.maxX)
        return ends.max() ?? line.typographicBounds.origin.x
    }

    /// The glyphs of `line`, each with its bounds and whether it draws a space.
    func glyphs(of line: Text.Layout.Line) -> [(bounds: CGRect, whitespace: Bool)] {
        let characters = Array(text.utf16)
        // The layout counts its characters from the first of the text.
        let first = layout.flatMap { $0.flatMap(\.characterIndices) }.min()
        return line.flatMap { run in
            run.map { glyph in
                let whitespace = glyph.characterIndices.allSatisfy { index in
                    guard let first else { return false }
                    let offset = first.distance(to: index)
                    return characters.indices.contains(offset) && Character(UnicodeScalar(characters[offset]) ?? "x").isWhitespace
                }
                return (glyph.typographicBounds.rect, whitespace)
            }
        }
    }
}

/// The layouts of a notification's texts, which OrcaNotificationText hands up
/// while a notification collects them: LocalNotificationTextLines' layouts and positions.
private struct NotificationTextLayoutKey: PreferenceKey {
    static var defaultValue: [NotificationTextLayout] { [] }

    static func reduce(value: inout [NotificationTextLayout], nextValue: () -> [NotificationTextLayout]) {
        value += nextValue()
    }
}

/// Compose's widthIn(max =): the content as wide as it wants to be, up to `maxWidth`.
private struct WidthAtMost: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        return content.sizeThatFits(ProposedViewSize(width: min(proposal.width ?? .infinity, maxWidth), height: proposal.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

/// PopNotification::init(): a text of up to six lines shows whole.
private let maxWholeLines = 6

/// render_text(): a collapsed text shows two lines.
private let collapsedLines = 2

/// PopNotification::render(): the minimize button of a text of more than three lines.
private let minimizableLines = 3

/// render_hypertext()'s colour of a notification of `level`.
private func notificationLinkColor(_ level: OrcaNotificationLevel) -> Color {
    switch level {
    case .error: notificationErrorLinkColor
    // render_hypertext(): the serious warning's link is a translucent black.
    case .seriousWarning: notificationSeriousWarningLinkColor
    default: notificationLinkColor
    }
}

/// PopNotification::render_hypertext(): the notification's underlined link, such as "Jump to".
public struct OrcaNotificationLink: View {
    private let text: String
    private let onClick: () -> Void
    @Environment(\.notificationLevel) private var level
    @Environment(\.orcaTheme) private var theme

    public init(_ text: String, onClick: @escaping () -> Void) {
        self.text = text
        self.onClick = onClick
    }

    public var body: some View {
        Button(action: onClick) {
            Text(text)
                .font(theme.typography.body13)
                .underline()
                .foregroundStyle(notificationLinkColor(level))
        }
        .buttonStyle(.clickable(in: theme.shapes.control))
        .padding(.top, 4)
    }
}

/// Body text line of a notification; an `error` line is in OrcaSlicer's error
/// colour, as PopNotification draws the text between <Error> marks.
public struct OrcaNotificationText: View {
    private let text: String
    private let emphasized: Bool
    private let error: Bool
    @Environment(\.notificationLevel) private var level
    @Environment(\.notificationTextLines) private var lines
    @Environment(\.orcaTheme) private var theme

    public init(_ text: String, emphasized: Bool = false, error: Bool = false) {
        self.text = text
        self.emphasized = emphasized
        self.error = error
    }

    public var body: some View {
        let color: Color =
            if level == .error || level == .seriousWarning { Color.white }
            else if error { notificationErrorColor }
            else if emphasized { theme.colors.onCanvasPanel }
            else { theme.colors.textSoft }
        Text(text)
            .font(emphasized ? theme.typography.head13 : theme.typography.body13)
            .foregroundStyle(color)
            // onTextLayout and onPlaced: the notification around learns where the text's lines end.
            .backgroundPreferenceValue(Text.LayoutKey.self) { layouts in
                if lines {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: NotificationTextLayoutKey.self,
                            value: layouts.map { NotificationTextLayout(origin: $0.origin, layout: $0.layout, height: proxy.size.height, text: text) }
                        )
                    }
                }
            }
    }
}

/// Slicing progress notification with its cancel link. `below` is what the
/// notification holds under a separator line, such as
/// SlicingProgressNotification's daily tips.
public struct OrcaProgressNotification<Below: View>: View {
    private let title: String
    private let detail: String?
    private let progress: Float
    private let cancelLabel: String
    private let onCancel: () -> Void
    private let below: Below?
    @Environment(\.orcaTheme) private var theme

    public init(
        _ title: String,
        detail: String?,
        progress: Float,
        cancelLabel: String,
        onCancel: @escaping () -> Void,
        @ViewBuilder below: () -> Below
    ) {
        self.title = title
        self.detail = detail
        self.progress = progress
        self.cancelLabel = cancelLabel
        self.onCancel = onCancel
        self.below = below()
    }

    public var body: some View {
        let colors = theme.colors
        // ProgressBarNotification keeps its lines and has no minimize button.
        OrcaNotification(collapsible: false) {
            HStack(spacing: 0) {
                Text(title)
                    .font(theme.typography.head13)
                    .foregroundStyle(colors.onCanvasPanel)
                Button(action: onCancel) {
                    Text(cancelLabel)
                        .font(theme.typography.body13)
                        .foregroundStyle(colors.accent)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.clickable(in: theme.shapes.control))
                .fixedSize()
                .padding(.leading, 16)
            }
            OrcaLinearProgress(progress: progress, color: colors.accent, trackColor: colors.canvasPanelSeparator)
                .frame(width: 240)
                .padding(.vertical, 6)
            if let detail {
                Text(detail)
                    .font(theme.typography.body12)
                    .foregroundStyle(colors.textSide)
            }
            if let below {
                Rectangle()
                    .fill(colors.canvasPanelSeparator)
                    .frame(width: 240, height: 1)
                    .padding(.vertical, 6)
                below
            }
        }
    }
}

extension OrcaProgressNotification where Below == EmptyView {
    public init(_ title: String, detail: String?, progress: Float, cancelLabel: String, onCancel: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.progress = progress
        self.cancelLabel = cancelLabel
        self.onCancel = onCancel
        self.below = nil
    }
}

/// Material 3's LinearProgressIndicator as the Android version draws it: a
/// 4 point line with round ends, the progress in `color`, a gap of 4 points
/// and the line's end before the rest of the track in `trackColor`, and the
/// stop dot in `color` at the track's end. It fills the width it is given, as
/// the progress notification gives it and core/ui's LoadProgressDialog.
public struct OrcaLinearProgress: View {
    private let progress: Float
    private let color: Color
    private let trackColor: Color

    public init(progress: Float, color: Color, trackColor: Color) {
        self.progress = progress
        self.color = color
        self.trackColor = trackColor
    }

    public var body: some View {
        let progress = CGFloat(min(max(progress, 0), 1))
        let color = color
        let trackColor = trackColor
        Canvas { context, size in
            let strokeWidth = size.height
            let y = size.height / 2
            // drawLinearIndicator(): a line between two fractions, its round ends kept inside.
            func line(_ startFraction: CGFloat, _ endFraction: CGFloat, _ lineColor: Color) {
                guard abs(endFraction - startFraction) > 0 else { return }
                let cap = strokeWidth / 2
                let start = min(max(startFraction * size.width, cap), size.width - cap)
                let end = min(max(endFraction * size.width, cap), size.width - cap)
                var path = Path()
                path.move(to: CGPoint(x: start, y: y))
                path.addLine(to: CGPoint(x: end, y: y))
                context.stroke(path, with: .color(lineColor), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round))
            }
            // LinearIndicatorTrackGapSize, widened by the round ends.
            let gapFraction = (4 + strokeWidth) / size.width
            let trackStart = progress + min(progress, gapFraction)
            if trackStart <= 1 {
                line(trackStart, 1, trackColor)
            }
            line(0, progress, color)
            // drawStopIndicator(): LinearTrackStopIndicatorSize at the end of the track.
            let stop = min(4, size.height)
            let offset = (size.height - stop) / 2
            context.fill(Path(ellipseIn: CGRect(x: size.width - stop - offset, y: y - stop / 2, width: stop, height: stop)), with: .color(color))
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityValue(Text(Double(progress), format: .percent.precision(.fractionLength(0))))
    }
}

private extension CGFloat {
    /// Kotlin's roundToInt(): to the nearest whole number, halves up.
    func roundToInt() -> Int {
        Int((self + 0.5).rounded(.down))
    }
}
