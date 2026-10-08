import SwiftUI

private let sidebarTogglePadding: CGFloat = 8

/// The width the sidebar collapse button takes at the start of the canvas,
/// touch target included. OrcaSlicer starts the canvas toolbar after it
/// (GLCanvas3D::get_main_toolbar_offset).
public let OrcaSidebarToggleSpace: CGFloat = sidebarTogglePadding * 2 + 48

/// Material's modal drawer, which the Android version's medium and compact
/// sidebars are: at most 360 points wide, with rounded trailing corners, over
/// a black scrim at 32 %.
private let drawerMaximumWidth: CGFloat = 360
private let drawerCornerRadius: CGFloat = 16
private let scrimOpacity = 0.32

/// The main window with OrcaSlicer's sidebar.
///
/// - Expanded: the tab bar spans the top; below it the sidebar is docked beside
///   the content and collapses, as on desktop, wider on a large window.
/// - Medium: the tab bar spans the top; below it the sidebar opens over the
///   content, which keeps the whole width, with a scrim over the rest. The
///   collapse button stays above the scrim at the panel's edge and closes it,
///   as do a tap on the scrim, VoiceOver's escape gesture, and a swipe towards
///   the edge.
/// - Compact: the sidebar is a drawer over the whole screen, tab bar included.
///   It opens with the collapse button and closes with a swipe, a tap on the
///   scrim, or VoiceOver's escape gesture.
///
/// Neither drawer opens with a swipe: the left edge belongs to the system's
/// back gesture, and a page in the content (the printer's web page) takes
/// sideways drags itself.
///
/// OrcaSlicer's collapse button sits in the top-left corner of the content in
/// every layout.
public struct OrcaSidebarLayout<TopBar: View, Sidebar: View, Content: View>: View {
    private let layout: OrcaWindowLayout
    @Binding private var sidebarVisible: Bool
    private let toggleDescription: String
    private let topBar: TopBar
    private let sidebar: Sidebar
    private let content: Content
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaSidebarWidth) private var sidebarWidth
    @GestureState private var drawerDrag: CGFloat = 0
    /// The width of the drawer, which a swipe closes past the half of.
    @State private var panelWidth = drawerMaximumWidth

    public init(
        layout: OrcaWindowLayout,
        sidebarVisible: Binding<Bool>,
        toggleDescription: String,
        @ViewBuilder topBar: () -> TopBar,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder content: () -> Content
    ) {
        self.layout = layout
        self._sidebarVisible = sidebarVisible
        self.toggleDescription = toggleDescription
        self.topBar = topBar()
        self.sidebar = sidebar()
        self.content = content()
    }

    public var body: some View {
        // The tab bar, the sidebar and the content keep their places in one
        // arrangement whatever the layout, rather than being drawn anew in
        // another, so a tablet that turns, or a window that changes class,
        // keeps the screens' state, open tools and scrolling.
        let drawer = layout != .expanded
        SidebarArrangement(layout: layout, dockedWidth: sidebarWidth, drawerDrag: drawerDrag) {
            topBar
                .accessibilityHidden(layout == .compact && sidebarVisible)
                .layoutValue(key: SidebarPartKey.self, value: .topBar)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(drawer && sidebarVisible)
                .layoutValue(key: SidebarPartKey.self, value: .content)
            if layout != .medium {
                toggle
                    .accessibilityHidden(drawer && sidebarVisible)
                    .layoutValue(key: SidebarPartKey.self, value: .contentToggle)
            }
            if drawer && sidebarVisible {
                Color.black.opacity(scrimOpacity)
                    .ignoresSafeArea()
                    .onTapGesture { sidebarVisible = false }
                    .transition(.opacity)
                    .accessibilityHidden(true)
                    .layoutValue(key: SidebarPartKey.self, value: .scrim)
            }
            if sidebarVisible {
                panel(drawer: drawer)
                    .layoutValue(key: SidebarPartKey.self, value: .sidebar)
            }
            if layout == .medium {
                // Over the scrim, at the edge of the panel, which it follows as it opens and closes.
                toggle
                    .layoutValue(key: SidebarPartKey.self, value: .panelToggle)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: sidebarVisible)
    }

    private var toggle: some View {
        OrcaSidebarToggle(contentDescription: toggleDescription) { sidebarVisible.toggle() }
            .padding(sidebarTogglePadding)
    }

    /// The sidebar, docked or in a drawer: the same view in every layout, so it
    /// keeps its state as the layout changes.
    private func panel(drawer: Bool) -> some View {
        let radius = drawer ? drawerCornerRadius : 0
        return sidebar
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                UnevenRoundedRectangle(bottomTrailingRadius: radius, topTrailingRadius: radius, style: .circular)
                    .fill(theme.colors.window)
                    .ignoresSafeArea()
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { panelWidth = $0 }
            .offset(x: drawer ? min(0, drawerDrag) : 0)
            .gesture(
                DragGesture(minimumDistance: 12)
                    .updating($drawerDrag) { value, state, _ in state = value.translation.width }
                    .onEnded { value in
                        // Closes past half its width, or on a fling towards the edge.
                        if value.translation.width < -panelWidth / 2 || value.predictedEndTranslation.width < -panelWidth {
                            sidebarVisible = false
                        }
                    },
                including: drawer ? .all : .subviews
            )
            .transition(.move(edge: .leading))
            .accessibilityAddTraits(drawer ? .isModal : [])
            .accessibilityAction(.escape) {
                if drawer { sidebarVisible = false }
            }
    }
}

/// What a view of OrcaSidebarLayout is, which SidebarArrangement places by.
private enum SidebarPart: Hashable {
    case topBar
    case content
    /// The collapse button at the top-left corner of the content, under a drawer.
    case contentToggle
    case scrim
    case sidebar
    /// The collapse button at the edge of the medium layout's panel, over its scrim.
    case panelToggle
}

private struct SidebarPartKey: LayoutValueKey {
    static let defaultValue = SidebarPart.content
}

/// The places of OrcaSidebarLayout's views in each layout: the tab bar on top,
/// the content below it, and the sidebar docked beside the content
/// (expanded), in a drawer over it (medium), or in a drawer over the whole
/// window (compact).
private struct SidebarArrangement: Layout {
    let layout: OrcaWindowLayout
    let dockedWidth: CGFloat
    let drawerDrag: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        func place(_ part: SidebarPart, in rect: CGRect) {
            for subview in subviews where subview[SidebarPartKey.self] == part {
                subview.place(at: rect.origin, anchor: .topLeading, proposal: ProposedViewSize(rect.size))
            }
        }
        func place(_ part: SidebarPart, at point: CGPoint) {
            for subview in subviews where subview[SidebarPartKey.self] == part {
                subview.place(at: point, anchor: .topLeading, proposal: .unspecified)
            }
        }
        let topBarHeight = subviews.first { $0[SidebarPartKey.self] == .topBar }?
            .sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height ?? 0
        let topBar = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: min(topBarHeight, bounds.height))
        let below = CGRect(x: bounds.minX, y: topBar.maxY, width: bounds.width, height: bounds.maxY - topBar.maxY)
        let sidebarShown = subviews.contains { $0[SidebarPartKey.self] == .sidebar }
        let drawerWidth = min(drawerMaximumWidth, bounds.width)
        place(.topBar, in: topBar)
        switch layout {
        case .expanded:
            let width = sidebarShown ? min(dockedWidth, below.width) : 0
            let content = CGRect(x: below.minX + width, y: below.minY, width: below.width - width, height: below.height)
            place(.sidebar, in: CGRect(x: below.minX, y: below.minY, width: width, height: below.height))
            place(.content, in: content)
            place(.contentToggle, at: content.origin)
        case .medium:
            place(.content, in: below)
            place(.scrim, in: below)
            place(.sidebar, in: CGRect(x: below.minX, y: below.minY, width: drawerWidth, height: below.height))
            let shown = sidebarShown ? min(max(drawerWidth + min(drawerDrag, 0), 0), drawerWidth) : 0
            place(.panelToggle, at: CGPoint(x: below.minX + shown, y: below.minY))
        case .compact:
            place(.content, in: below)
            place(.contentToggle, at: below.origin)
            place(.scrim, in: bounds)
            place(.sidebar, in: CGRect(x: bounds.minX, y: bounds.minY, width: drawerWidth, height: bounds.height))
        }
    }
}
