// How the Android version's dialogs and bottom sheets show on iOS.
//
// Compose shows a dialog while its composable is called, `if (shown)
// XDialog(...)`, and the dialog's onDismissRequest asks the caller to stop
// calling it. SwiftUI presents an alert or a sheet while a binding says so,
// sets the binding itself when the user dismisses it, and presents it again
// while the binding still says so. A dialog of this package is a ViewModifier
// named as its composable, presented while its value is set (nil hides it):
// dialogAlert and dialogSheet present it, and keep a dialog the user answered
// or dismissed away until the caller's state lets it go or shows another. The
// features present their own dialogs with them, and with DialogSheet, as
// this package does.
//
// A dialog the Android version shows with the design system's OrcaSheet,
// OrcaFullScreenDialog or OrcaPickerSheet presents itself with their modifiers
// (orcaSheet, orcaFullScreenDialog, orcaPickerSheet), which present the same
// way and pick a sheet, a full-screen cover or a popover by the window; its
// content then sets no presentation detents, sizing or background of its own.

import CoreDesignSystem
import SwiftUI

extension View {
    /// AlertDialog with a title, a text and buttons: iOS's alert, shown while
    /// `value` is set, with the `title` (empty for a dialog without one) and the
    /// message and buttons of the value it shows, which it keeps while it goes
    /// away. A button answers it, so it stays away once one was pressed, until
    /// `value` changes.
    public func dialogAlert<Value: Equatable, Actions: View, Message: View>(
        _ title: String,
        value: Value?,
        @ViewBuilder actions: @escaping (Value) -> Actions,
        @ViewBuilder message: @escaping (Value) -> Message
    ) -> some View {
        modifier(AlertPresentation(title: title, value: value, actions: actions, message: message))
    }

    /// dialogAlert(_:value:actions:message:) of a dialog shown while `isPresented`.
    public func dialogAlert<Actions: View, Message: View>(
        _ title: String,
        isPresented: Bool,
        @ViewBuilder actions: @escaping () -> Actions,
        @ViewBuilder message: @escaping () -> Message
    ) -> some View {
        dialogAlert(title, value: isPresented ? true : nil, actions: { _ in actions() }, message: { _ in message() })
    }

    /// A dialog or a bottom sheet: iOS's sheet of `content`, shown while `value`
    /// is set, with the value it shows, which it keeps while it goes away. A
    /// swipe down, or a tap outside a form sheet on an iPad, is Compose's
    /// onDismissRequest, after which the sheet stays away until `value` changes.
    public func dialogSheet<Value: Equatable, Sheet: View>(
        value: Value?,
        onDismissRequest: @escaping () -> Void,
        @ViewBuilder content: @escaping (Value) -> Sheet
    ) -> some View {
        modifier(SheetPresentation(value: value, onDismissRequest: onDismissRequest, sheet: content))
    }

    /// dialogSheet(value:onDismissRequest:content:) of a dialog shown while `isPresented`.
    public func dialogSheet<Sheet: View>(
        isPresented: Bool,
        onDismissRequest: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Sheet
    ) -> some View {
        dialogSheet(value: isPresented ? true : nil, onDismissRequest: onDismissRequest, content: { _ in content() })
    }
}

private struct AlertPresentation<Value: Equatable, Actions: View, Message: View>: ViewModifier {
    let title: String
    let value: Value?
    let actions: (Value) -> Actions
    let message: (Value) -> Message
    /// The value shown last, which the alert keeps while it goes away.
    @State private var shown: Value?
    /// A button answered the alert of the value.
    @State private var answered = false

    func body(content: Content) -> some View {
        content
            .alert(
                title,
                isPresented: Binding(
                    get: { value != nil && !answered },
                    set: { presented in
                        if !presented { answered = true }
                    }
                ),
                presenting: value ?? shown,
                actions: actions,
                message: message
            )
            .onChange(of: value, initial: true) {
                answered = false
                if let value { shown = value }
            }
    }
}

private struct SheetPresentation<Value: Equatable, Sheet: View>: ViewModifier {
    let value: Value?
    let onDismissRequest: () -> Void
    let sheet: (Value) -> Sheet
    /// The value shown last, which the sheet keeps while it goes away.
    @State private var shown: Value?
    /// The user dismissed the sheet of the value.
    @State private var dismissed = false

    func body(content: Content) -> some View {
        content
            .sheet(
                isPresented: Binding(
                    get: { value != nil && !dismissed },
                    set: { presented in
                        // Only the user's dismissal sets it: a sheet the caller's state hides goes by itself.
                        if !presented, value != nil, !dismissed {
                            dismissed = true
                            onDismissRequest()
                        }
                    }
                )
            ) {
                if let value = value ?? shown { sheet(value) }
            }
            .onChange(of: value, initial: true) {
                dismissed = false
                if let value { shown = value }
            }
    }
}

/// A button of a dialog's navigation bar, the OrcaButton of Compose's
/// confirmButton or dismissButton: its text, whether it can be pressed, and
/// what it does.
public struct DialogButton {
    let text: String
    let enabled: Bool
    let action: () -> Void

    public init(_ text: String, enabled: Bool = true, action: @escaping () -> Void) {
        self.text = text
        self.enabled = enabled
        self.action = action
    }
}

/// AlertDialog with more than a title, a text and buttons, or a Dialog, as iOS
/// shows such a dialog: a sheet whose navigation bar holds its title, the
/// dismiss button (Cancel) at the start and the confirm button (OK) at the
/// end, over its content in OrcaSlicer's colours, which scrolls once it is
/// taller than the screen. The sheet is as tall as its content and bars; on
/// an iPad it is a form sheet, of the form's size.
public struct DialogSheet<Content: View>: View {
    private let title: String
    private let dismiss: DialogButton?
    private let confirm: DialogButton?
    private let content: Content
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaWindowLayout) private var layout
    @State private var contentHeight: CGFloat = 0
    /// The navigation bar above the content and the inset below it.
    @State private var bars: CGFloat = 0

    public init(_ title: String, dismiss: DialogButton?, confirm: DialogButton?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.dismiss = dismiss
        self.confirm = confirm
        self.content = content()
    }

    public var body: some View {
        let colors = theme.colors
        // A wide window's form sheet keeps the form's size: a height of the
        // content's as its detent sends UIKit's keyboard handling of the form
        // sheet round without end once a field takes the focus, and the app
        // spins on the main thread.
        let detents: Set<PresentationDetent> = if layout.wide {
            [.large]
        } else {
            contentHeight > 0 ? [.height(contentHeight + bars)] : [.medium]
        }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content
                }
                // textContentColor
                .foregroundStyle(colors.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background {
                // The safe area of the sheet but the keyboard's: the bar and the
                // home indicator. The keyboard's part follows the sheet's height,
                // which would follow it in turn and never settle; iOS lifts the
                // sheet over the keyboard itself.
                Color.clear
                    .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { bars = $0 }
                    .ignoresSafeArea(.keyboard)
            }
            .background(colors.window)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if let dismiss {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(dismiss.text, action: dismiss.action)
                            .disabled(!dismiss.enabled)
                    }
                }
                if let confirm {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(confirm.text, action: confirm.action)
                            .disabled(!confirm.enabled)
                    }
                }
            }
        }
        .tint(colors.accent)
        .presentationDetents(detents)
        .presentationSizing(.form)
        .presentationBackground(colors.window)
    }
}

/// ModalBottomSheet as iOS's sheet: its drag indicator where the Android
/// version's OrcaSheetHandle stands, the content under it from the top, in
/// OrcaSlicer's window colour, at the `detents` given: [.medium, .large] for
/// a sheet that opens half way, [.large] for one that skips that
/// (skipPartiallyExpanded).
public struct BottomSheet<Content: View>: View {
    private let detents: Set<PresentationDetent>
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    public init(detents: Set<PresentationDetent> = [.medium, .large], @ViewBuilder content: () -> Content) {
        self.detents = detents
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OrcaSheetHandle()
                .frame(maxWidth: .infinity)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(theme.colors.text)
        .tint(theme.colors.accent)
        .presentationDetents(detents)
        .presentationBackground(theme.colors.window)
    }
}

extension View {
    /// Compose's `heightIn(max = maxHeight)` of a list in an OrcaSheet or an
    /// OrcaPickerSheet. The drop-down and the dialog of a larger window are as
    /// tall as their content, and the list stops at `maxHeight` in them as in
    /// the Android version; Android's sheet of a phone is as tall as its
    /// content too, but iOS's is as tall as its detent, and the list takes
    /// the rest of it.
    public func sheetListHeight(max maxHeight: CGFloat) -> some View {
        modifier(SheetListHeight(maxHeight: maxHeight))
    }
}

private struct SheetListHeight: ViewModifier {
    let maxHeight: CGFloat
    @Environment(\.orcaWindowLayout) private var layout

    func body(content: Content) -> some View {
        // OrcaSheet and OrcaPickerSheet are iOS's bottom sheet on a compact window alone.
        content.frame(maxHeight: layout == .compact ? .infinity : maxHeight)
    }
}

/// The OrcaPickerAnchors of a form's combo boxes by `Key`, each made the first
/// time it is asked for and kept while the form is shown: Compose's
/// `remember { keys.associateWith { OrcaPickerAnchor() } }`, or a remembered
/// HashMap filled with getOrPut. A view keeps it in its state,
/// `@State private var anchors = PickerAnchors<Key>()`.
@MainActor
public final class PickerAnchors<Key: Hashable> {
    private var anchors: [Key: OrcaPickerAnchor] = [:]

    public init() {}

    /// The anchor of `key`'s combo box.
    public func callAsFunction(_ key: Key) -> OrcaPickerAnchor {
        if let anchor = anchors[key] { return anchor }
        let anchor = OrcaPickerAnchor()
        anchors[key] = anchor
        return anchor
    }
}
