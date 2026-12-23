import SwiftUI

// How the Android version's sheets and dialogs show on iOS. Compose shows one
// while its composable is called, `if (shown) OrcaSheet(...)`, and its
// onDismissRequest asks the caller to stop calling it. Here each is a
// ViewModifier named as its composable, presented while its value is set (nil
// hides it), as core/ui's dialogSheet presents its dialogs: it keeps the value
// it shows while it goes away, and a dialog the user dismissed stays away until
// the caller's state lets it go or shows another. iOS presents them, as sheets,
// full-screen covers and popovers; inside, they have OrcaSlicer's colours.

/// The widths of OrcaSlicer's dialogs a sheet becomes on a large window.
public enum OrcaDialogWidth {
    /// A small dialog: a question, a few choices (MessageDialog, 400 px wide).
    public static let small: CGFloat = 420

    /// A dialog of a form or a list, as most of OrcaSlicer's are.
    public static let medium: CGFloat = 560

    /// A dialog of a table or of two panes.
    public static let large: CGFloat = 760
}

/// A window that a phone opens as a bottom sheet, and a larger window as a
/// dialog in its middle, `dialogWidth` wide as the OrcaSlicer dialog it stands
/// for: a sheet across a tablet's width is far from where the user looks, and
/// a desktop app opens its dialogs over the window. The content's own insets
/// padding is consumed in the dialog, which no system bar overlaps.
///
/// iOS: on a phone, iOS's sheet at half the screen or all of it, or at all of
/// it with `skipPartiallyExpanded`, with its drag indicator; on a larger
/// window, iOS's sheet `dialogWidth` wide in the middle of the window and as
/// tall as its content, within the window (OrcaDialogSurface). Both are in
/// OrcaSlicer's window colour, the content in a column from the top. A swipe
/// down, a tap beside the dialog, or the dialog's close button is
/// onDismissRequest.
public struct OrcaSheet<Value: Equatable, SheetContent: View>: ViewModifier {
    private let value: Value?
    private let onDismissRequest: () -> Void
    private let dialogWidth: CGFloat
    private let skipPartiallyExpanded: Bool
    private let content: (Value) -> SheetContent
    @Environment(\.orcaWindowLayout) private var layout
    @State private var presentation = PresentationState<Value>()

    /// - Parameter skipPartiallyExpanded: The sheet opens at full height, as a long one does.
    public init(
        value: Value?,
        onDismissRequest: @escaping () -> Void,
        dialogWidth: CGFloat = OrcaDialogWidth.medium,
        skipPartiallyExpanded: Bool = false,
        @ViewBuilder content: @escaping (Value) -> SheetContent
    ) {
        self.value = value
        self.onDismissRequest = onDismissRequest
        self.dialogWidth = dialogWidth
        self.skipPartiallyExpanded = skipPartiallyExpanded
        self.content = content
    }

    public func body(content host: Content) -> some View {
        let compact = layout == .compact
        host
            .sheet(isPresented: presented(true)) {
                if let value = value ?? presentation.shown {
                    SheetFrame(compact: compact, dialogWidth: dialogWidth, skipPartiallyExpanded: skipPartiallyExpanded) {
                        content(value)
                    }
                }
            }
            .modifier(PresentationTracking(value: value, presentation: $presentation))
    }

    /// Presented as `kind` while `value` is set and the user has not dismissed
    /// it. Only the user's dismissal sets it, which is onDismissRequest; a
    /// presentation the caller's state hides goes by itself.
    private func presented(_ kind: Bool) -> Binding<Bool> {
        Binding(
            get: { kind && value != nil && !presentation.dismissed },
            set: { presented in
                if !presented, kind, value != nil, !presentation.dismissed {
                    presentation.dismissed = true
                    onDismissRequest()
                }
            }
        )
    }
}

extension View {
    /// OrcaSheet while `value` is set, of the value it shows.
    public func orcaSheet<Value: Equatable, SheetContent: View>(
        value: Value?,
        onDismissRequest: @escaping () -> Void,
        dialogWidth: CGFloat = OrcaDialogWidth.medium,
        skipPartiallyExpanded: Bool = false,
        @ViewBuilder content: @escaping (Value) -> SheetContent
    ) -> some View {
        modifier(
            OrcaSheet(
                value: value,
                onDismissRequest: onDismissRequest,
                dialogWidth: dialogWidth,
                skipPartiallyExpanded: skipPartiallyExpanded,
                content: content
            )
        )
    }

    /// OrcaSheet while `isPresented`.
    public func orcaSheet<SheetContent: View>(
        isPresented: Bool,
        onDismissRequest: @escaping () -> Void,
        dialogWidth: CGFloat = OrcaDialogWidth.medium,
        skipPartiallyExpanded: Bool = false,
        @ViewBuilder content: @escaping () -> SheetContent
    ) -> some View {
        orcaSheet(
            value: isPresented ? true : nil,
            onDismissRequest: onDismissRequest,
            dialogWidth: dialogWidth,
            skipPartiallyExpanded: skipPartiallyExpanded,
            content: { _ in content() }
        )
    }
}

/// The inside of OrcaSheet's sheet: on a phone ModalBottomSheet's, its handle
/// where iOS draws the drag indicator and the content under it from the top;
/// on a larger window the dialog's column.
private struct SheetFrame<Content: View>: View {
    let compact: Bool
    let dialogWidth: CGFloat
    let skipPartiallyExpanded: Bool
    @ViewBuilder let content: Content
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if compact {
            VStack(alignment: .leading, spacing: 0) {
                OrcaSheetHandle()
                    .frame(maxWidth: .infinity)
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .foregroundStyle(theme.colors.text)
            .tint(theme.colors.accent)
            .presentationDetents(skipPartiallyExpanded ? [.large] : [.medium, .large])
            .presentationBackground(theme.colors.window)
        } else {
            OrcaDialogSurface(width: dialogWidth) {
                VStack(alignment: .leading, spacing: 0) {
                    DialogCaption()
                    content
                }
                .padding(.bottom, 8)
            }
        }
    }
}

/// The caption of a dialog on a larger window, with the button that closes it,
/// as the desktop's dialogs have one.
///
/// iOS: Android closes the dialog with its Back, which an iPad has none of, and
/// nothing on the screen tells that a tap beside the dialog closes it.
private struct DialogCaption: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.orcaNotificationLabels) private var labels

    var body: some View {
        OrcaIconButton(image: Image(systemName: "xmark"), contentDescription: labels.close, onClick: { dismiss() })
            .accessibilityIdentifier("OrcaDialogClose")
            .padding(.trailing, 4)
            .frame(maxWidth: .infinity, minHeight: captionHeight, alignment: .trailing)
    }
}

/// The frame of a dialog on a large window: OrcaSlicer's window colour and
/// corners, `width` wide while the window has room, with a margin to the
/// window's edges.
///
/// iOS: the frame is the sheet the dialog is presented in, which the content
/// in it sets up: `width` wide and as tall as the content, within the window
/// less the margin, in OrcaSlicer's window colour, with iOS's corners and
/// shadow. Apply it at the top of a sheet's content, as OrcaSheet does. Where
/// iOS gives the sheet the whole screen, as on a phone in landscape, the
/// content stands at its top.
public struct OrcaDialogSurface<Content: View>: View {
    private let width: CGFloat
    private let content: Content
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaWindowSize) private var window
    /// The height the content would take, which the sheet fits again as it changes.
    @State private var idealHeight: CGFloat = 0

    public init(width: CGFloat, @ViewBuilder content: () -> Content) {
        self.width = width
        self.content = content()
    }

    public var body: some View {
        IdealHeightReader {
            content
                .frame(maxWidth: .infinity, alignment: .topLeading)
            Color.clear
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { idealHeight = $0 }
                .accessibilityHidden(true)
        }
        // The ideal height of the root as well: iOS 27 asks the sizing again only when the
        // root's own size changes, and left a dialog as tall as its content was while it loaded.
        .frame(idealHeight: idealHeight > 0 ? idealHeight : nil, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(theme.colors.text)
        .tint(theme.colors.accent)
        .presentationSizing(DialogSizing(width: width, height: nil, window: window, idealHeight: idealHeight))
        .presentationBackground(theme.colors.window)
    }
}

/// Lays out its first view, the content, in what it is given, and gives the
/// second, a probe, the height the content would take at that width: the
/// probe's frame tells the content's own height as it changes, whatever the
/// sheet's height is when it does, as Compose's Dialog measures its content
/// again.
private struct IdealHeightReader: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        content.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        let ideal = content.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        for probe in subviews.dropFirst() {
            probe.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: 0, height: ideal))
        }
    }
}

/// A dialog that covers a phone's window, as one of OrcaSlicer's larger dialogs
/// has no room there otherwise, and on a larger window stands in its middle at
/// the dialog's own size (`width` × `height`, within the window), as the
/// desktop opens it over the plater. `content` fills it with its caption bar
/// first; the insets of the system bars are its own concern on a phone only.
///
/// iOS: on a phone iOS's full-screen cover, on a larger window iOS's sheet of
/// the dialog's size in the middle, both in OrcaSlicer's window colour. The
/// content's own buttons close it on a phone; on a larger window a swipe down,
/// or a tap beside it, is onDismissRequest.
public struct OrcaFullScreenDialog<Value: Equatable, DialogContent: View>: ViewModifier {
    private let value: Value?
    private let onDismissRequest: () -> Void
    private let width: CGFloat
    private let height: CGFloat
    private let content: (Value) -> DialogContent
    @Environment(\.orcaWindowLayout) private var layout
    @State private var presentation = PresentationState<Value>()

    public init(
        value: Value?,
        onDismissRequest: @escaping () -> Void,
        width: CGFloat,
        height: CGFloat,
        @ViewBuilder content: @escaping (Value) -> DialogContent
    ) {
        self.value = value
        self.onDismissRequest = onDismissRequest
        self.width = width
        self.height = height
        self.content = content
    }

    public func body(content host: Content) -> some View {
        #if os(iOS)
        let cover = layout == .compact
        #else
        // A Mac has no full-screen cover: the sheet.
        let cover = false
        #endif
        host
            .sheet(isPresented: presented(!cover)) {
                if let value = value ?? presentation.shown {
                    FullScreenDialogFrame(size: CGSize(width: width, height: height)) { content(value) }
                }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: presented(cover)) {
                if let value = value ?? presentation.shown {
                    FullScreenDialogFrame(size: nil) { content(value) }
                }
            }
            #endif
            .modifier(PresentationTracking(value: value, presentation: $presentation))
    }

    /// Presented as `kind` while `value` is set and the user has not dismissed
    /// it. Only the user's dismissal sets it, which is onDismissRequest; a
    /// presentation the caller's state hides goes by itself.
    private func presented(_ kind: Bool) -> Binding<Bool> {
        Binding(
            get: { kind && value != nil && !presentation.dismissed },
            set: { presented in
                if !presented, kind, value != nil, !presentation.dismissed {
                    presentation.dismissed = true
                    onDismissRequest()
                }
            }
        )
    }
}

extension View {
    /// OrcaFullScreenDialog while `value` is set, of the value it shows.
    public func orcaFullScreenDialog<Value: Equatable, DialogContent: View>(
        value: Value?,
        onDismissRequest: @escaping () -> Void,
        width: CGFloat,
        height: CGFloat,
        @ViewBuilder content: @escaping (Value) -> DialogContent
    ) -> some View {
        modifier(OrcaFullScreenDialog(value: value, onDismissRequest: onDismissRequest, width: width, height: height, content: content))
    }

    /// OrcaFullScreenDialog while `isPresented`.
    public func orcaFullScreenDialog<DialogContent: View>(
        isPresented: Bool,
        onDismissRequest: @escaping () -> Void,
        width: CGFloat,
        height: CGFloat,
        @ViewBuilder content: @escaping () -> DialogContent
    ) -> some View {
        orcaFullScreenDialog(
            value: isPresented ? true : nil,
            onDismissRequest: onDismissRequest,
            width: width,
            height: height,
            content: { _ in content() }
        )
    }
}

/// The inside of OrcaFullScreenDialog: the content filling it over OrcaSlicer's
/// window colour, which runs under the system bars on a phone; on a larger
/// window the sheet of `size`, within the window.
private struct FullScreenDialogFrame<Content: View>: View {
    let size: CGSize?
    @ViewBuilder let content: Content
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaWindowSize) private var window

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(theme.colors.text)
            .tint(theme.colors.accent)
            .background(theme.colors.window)
            .presentationSizing(size.map { DialogSizing(width: $0.width, height: $0.height, window: window) } ?? DialogSizing.automatic)
            .presentationBackground(theme.colors.window)
    }
}

/// Where a field is in its window, for the list it opens to drop down from it
/// (OrcaPickerSheet); orcaPickerAnchor(_:) keeps it up to date.
///
/// iOS: a view keeps it in its state, `@State private var anchor = rememberOrcaPickerAnchor()`.
@MainActor
@Observable
public final class OrcaPickerAnchor {
    /// The field's frame in the global coordinate space.
    var bounds: CGRect?

    public init() {}
}

/// An OrcaPickerAnchor for as long as the view is shown.
///
/// iOS: SwiftUI remembers it in the view's state,
/// `@State private var anchor = rememberOrcaPickerAnchor()`.
@MainActor
public func rememberOrcaPickerAnchor() -> OrcaPickerAnchor {
    OrcaPickerAnchor()
}

extension View {
    /// Marks the field `anchor` stands for.
    public func orcaPickerAnchor(_ anchor: OrcaPickerAnchor) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { anchor.bounds = $0 }
    }
}

/// The list of a combo box's values, such as the presets of the sidebar: a
/// bottom sheet on a phone, which has no room for a list under the field, and
/// on a larger window the drop-down of OrcaSlicer's combo box, under the field
/// of `anchor` (or over it where the window ends) and at least as wide. Without
/// a field to drop down from it is a dialog. `title` heads the sheet and the
/// dialog; the drop-down hangs under its field and needs none.
///
/// iOS: the sheet and the dialog are OrcaSheet's; the drop-down is iOS's
/// popover from the field, which iOS places under it, or over it where the
/// window ends, as a popover in a phone's window too, in OrcaSlicer's window
/// colour. A tap beside the drop-down is onDismissRequest. The modifier stands
/// on a view of the same window or sheet as the field, as the dialogs of a
/// screen do.
public struct OrcaPickerSheet<Value: Equatable, SheetContent: View>: ViewModifier {
    private let value: Value?
    private let anchor: OrcaPickerAnchor?
    private let onDismissRequest: () -> Void
    private let title: String?
    private let skipPartiallyExpanded: Bool
    private let minPopupWidth: CGFloat
    private let content: (Value) -> SheetContent
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaWindowSize) private var window
    @State private var presentation = PresentationState<Value>()

    /// - Parameter minPopupWidth: The drop-down's least width, which a narrow field widens to.
    public init(
        value: Value?,
        anchor: OrcaPickerAnchor?,
        onDismissRequest: @escaping () -> Void,
        title: String? = nil,
        skipPartiallyExpanded: Bool = false,
        minPopupWidth: CGFloat = defaultMinPopupWidth,
        @ViewBuilder content: @escaping (Value) -> SheetContent
    ) {
        self.value = value
        self.anchor = anchor
        self.onDismissRequest = onDismissRequest
        self.title = title
        self.skipPartiallyExpanded = skipPartiallyExpanded
        self.minPopupWidth = minPopupWidth
        self.content = content
    }

    public func body(content host: Content) -> some View {
        // Read while the list shows only, so that a field which moves does not draw the screen again.
        let bounds = value != nil ? anchor?.bounds : nil
        let dropDown = layout != .compact && bounds != nil
        let compact = layout == .compact
        let field = bounds ?? .zero
        let margin = popupMargin
        // At least as wide as the field and the least width, within the window.
        let width = min(max(field.width, minPopupWidth), window.width > 0 ? max(window.width - margin * 2, 0) : .infinity)
        host
            .sheet(isPresented: presented(!dropDown)) {
                if let value = value ?? presentation.shown {
                    // The sheet of the phone, and the dialog of a window without the field.
                    SheetFrame(compact: compact, dialogWidth: OrcaDialogWidth.medium, skipPartiallyExpanded: skipPartiallyExpanded) {
                        if let title { PickerTitle(title) }
                        content(value)
                    }
                }
            }
            .background {
                GeometryReader { proxy in
                    // The field's frame where the popover stands, this view's.
                    let origin = proxy.frame(in: .global).origin
                    Color.clear
                        .popover(
                            isPresented: presented(dropDown),
                            attachmentAnchor: .rect(.rect(field.offsetBy(dx: -origin.x, dy: -origin.y)))
                        ) {
                            if let value = value ?? presentation.shown {
                                PickerDropDown(width: width) { content(value) }
                            }
                        }
                }
            }
            .modifier(PresentationTracking(value: value, presentation: $presentation))
    }

    /// Presented as `kind` while `value` is set and the user has not dismissed
    /// it. Only the user's dismissal sets it, which is onDismissRequest; a
    /// presentation the caller's state hides goes by itself.
    private func presented(_ kind: Bool) -> Binding<Bool> {
        Binding(
            get: { kind && value != nil && !presentation.dismissed },
            set: { presented in
                if !presented, kind, value != nil, !presentation.dismissed {
                    presentation.dismissed = true
                    onDismissRequest()
                }
            }
        )
    }
}

extension View {
    /// OrcaPickerSheet while `value` is set, of the value it shows.
    public func orcaPickerSheet<Value: Equatable, SheetContent: View>(
        value: Value?,
        anchor: OrcaPickerAnchor?,
        onDismissRequest: @escaping () -> Void,
        title: String? = nil,
        skipPartiallyExpanded: Bool = false,
        minPopupWidth: CGFloat = defaultMinPopupWidth,
        @ViewBuilder content: @escaping (Value) -> SheetContent
    ) -> some View {
        modifier(
            OrcaPickerSheet(
                value: value,
                anchor: anchor,
                onDismissRequest: onDismissRequest,
                title: title,
                skipPartiallyExpanded: skipPartiallyExpanded,
                minPopupWidth: minPopupWidth,
                content: content
            )
        )
    }

    /// OrcaPickerSheet while `isPresented`.
    public func orcaPickerSheet<SheetContent: View>(
        isPresented: Bool,
        anchor: OrcaPickerAnchor?,
        onDismissRequest: @escaping () -> Void,
        title: String? = nil,
        skipPartiallyExpanded: Bool = false,
        minPopupWidth: CGFloat = defaultMinPopupWidth,
        @ViewBuilder content: @escaping () -> SheetContent
    ) -> some View {
        orcaPickerSheet(
            value: isPresented ? true : nil,
            anchor: anchor,
            onDismissRequest: onDismissRequest,
            title: title,
            skipPartiallyExpanded: skipPartiallyExpanded,
            minPopupWidth: minPopupWidth,
            content: { _ in content() }
        )
    }
}

/// The heading of a sheet or a dialog of values.
private struct PickerTitle: View {
    let title: String
    @Environment(\.orcaTheme) private var theme

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.head16)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// OrcaPickerSheet's drop-down: the content in a column, `width` wide, in
/// OrcaSlicer's window colour, in iOS's popover, which takes the side of the
/// field with room and keeps within the window.
private struct PickerDropDown<Content: View>: View {
    let width: CGFloat
    @ViewBuilder let content: Content
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.vertical, 4)
        .frame(width: width, alignment: .topLeading)
        .foregroundStyle(theme.colors.text)
        .tint(theme.colors.accent)
        .presentationCompactAdaptation(.popover)
        .presentationBackground(theme.colors.window)
    }
}

/// The size of a sheet that is a dialog on a larger window: `width` wide and
/// `height` tall, or as tall as its content, within the window less the
/// dialog's margins; without a width the sheet's own (automatic). The
/// content's height is `idealHeight` once OrcaDialogSurface has measured it,
/// which also makes the sizing differ when the content grows or shrinks, so
/// the sheet fits it again; before that, the root's.
private struct DialogSizing: PresentationSizing {
    let width: CGFloat?
    let height: CGFloat?
    let window: CGSize
    var idealHeight: CGFloat = 0

    static let automatic = DialogSizing(width: nil, height: nil, window: .zero)

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        guard let width else { return AutomaticPresentationSizing.automatic.proposedSize(for: root, context: context) }
        let fittedWidth = within(width, window.width)
        let contentHeight = idealHeight > 0 ? idealHeight : root.sizeThatFits(ProposedViewSize(width: fittedWidth, height: nil)).height
        return ProposedViewSize(width: fittedWidth, height: within(height ?? contentHeight, window.height))
    }

    private func within(_ length: CGFloat, _ room: CGFloat) -> CGFloat {
        room > 0 ? max(min(length, room - dialogMargin * 2), 0) : length
    }
}

/// What a presentation of this file keeps of its value: the value shown last,
/// which it keeps while it goes away, and whether the user dismissed it.
private struct PresentationState<Value: Equatable> {
    var shown: Value?
    var dismissed = false
}

/// Keeps a PresentationState up to date with its value: a new value shows
/// again, and is the value the presentation keeps while it goes away.
private struct PresentationTracking<Value: Equatable>: ViewModifier {
    let value: Value?
    @Binding var presentation: PresentationState<Value>

    func body(content: Content) -> some View {
        content
            .onChange(of: value, initial: true) {
                presentation.dismissed = false
                if let value { presentation.shown = value }
            }
    }
}

private let dialogMargin: CGFloat = 24
private let captionHeight: CGFloat = 44
/// MIN_POPUP_WIDTH, under another name than the parameter it is the default of,
/// which a default argument of a public function can read.
@usableFromInline let defaultMinPopupWidth: CGFloat = 280
private let popupMargin: CGFloat = 8
