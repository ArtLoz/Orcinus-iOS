// Port of :core:ui shortcuts/KeyboardShortcuts.kt of the Android version.
//
// Compose's effects become SwiftUI's view life: a handler, the canvas's focus
// and the canvas's state are the keyboard's from the moment their view
// appears (onAppear, DisposableEffect's start) until it disappears
// (onDisappear, onDispose), and again when what keys them changes (onChange).
// Compose's focus is SwiftUI's: the canvas is a view the keyboard can focus
// (focusable()), whose @FocusState tells the keyboard whether it holds the focus.
//
// iOS: the model's KeyPress shares its name with SwiftUI's, so this file writes
// CoreModel.KeyPress.

import CoreModel
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// What the Prepare page's canvas shows that decides where a key goes (see [ShortcutContext]).
public struct CanvasShortcutState: Hashable, Sendable {
    public var tool: CanvasTool?
    public var selected: Bool
    public var layerEditing: Bool
    public var arrangeOpen: Bool
    public var assemblyView: Bool

    public init(tool: CanvasTool? = nil, selected: Bool = false, layerEditing: Bool = false, arrangeOpen: Bool = false, assemblyView: Bool = false) {
        self.tool = tool
        self.selected = selected
        self.layerEditing = layerEditing
        self.arrangeOpen = arrangeOpen
        self.assemblyView = assemblyView
    }
}

/// What a page does with a shortcut's action; true when it did something with it.
///
/// iOS: an object around the function, as Kotlin's lambda is an object of the
/// fun interface, so the keyboard lets go of the very handler it was given.
@MainActor
public final class ShortcutTarget {
    private let handler: (ShortcutAction) -> Bool

    public init(_ handle: @escaping (ShortcutAction) -> Bool) {
        handler = handle
    }

    public func handle(_ action: ShortcutAction) -> Bool { handler(action) }
}

/// AppActionRunResult's message of an action a page took: Info, or Error with [error].
public struct ShortcutReport: Hashable, Sendable {
    public var text: OrcaText
    public var error: Bool

    public init(text: OrcaText, error: Bool = false) {
        self.text = text
        self.error = error
    }
}

/// An action a page took, with what it reported of it; null [report] when it had nothing to say.
public struct ShortcutOutcome: Hashable, Sendable {
    public var report: ShortcutReport?

    public init(report: ShortcutReport?) {
        self.report = report
    }
}

/// The app's keyboard, as OrcaSlicer's main window has it: the activity hands
/// every key over before the views see it, [resolve] tells what it asks for
/// where it is pressed, and the pages shown do it. A page adds its
/// [ShortcutTarget] while it is shown, the latest first; a key none of them
/// does goes on to the views, as an unhandled key does on the desktop.
///
/// iOS: the app's root keeps it for the life of the app, as MainActivity does,
/// and hands it every key press it maps (toKeyPress() of a UIPress or of
/// SwiftUI's KeyPress) before the views take it.
@MainActor
public final class KeyboardShortcuts {
    private let resolve: (CoreModel.KeyPress, ShortcutContext) -> ShortcutAction?

    public init(resolve: @escaping (CoreModel.KeyPress, ShortcutContext) -> ShortcutAction?) {
        self.resolve = resolve
    }

    /// The workspace's tab shown.
    public var page: ShortcutPage = .other

    /// A page stands over the workspace, which keeps its keys.
    public var covered = false

    /// What the Prepare page's canvas shows; the default while it is not shown.
    public var prepareCanvas = CanvasShortcutState()

    private var focusedCanvases = Set<ShortcutPage>()
    private var handlers: [ShortcutTarget] = []

    /// The keys whose press a page took, whose release it takes too.
    private var heldKeys = Set<ShortcutKey>()

    /// Where a key goes now, with a text field taking the keys when [typing].
    public func context(typing: Bool) -> ShortcutContext {
        let prepare = page == .prepare
        let canvas = prepare ? prepareCanvas : CanvasShortcutState()
        return ShortcutContext(
            page: page,
            covered: covered,
            typing: typing,
            canvasFocused: focusedCanvases.contains(page),
            tool: canvas.tool,
            selected: canvas.selected,
            layerEditing: canvas.layerEditing,
            arrangeOpen: canvas.arrangeOpen,
            assemblyView: canvas.assemblyView
        )
    }

    /// A key went down or up; true when a page took it, which then goes no further.
    public func dispatch(_ press: CoreModel.KeyPress, typing: Bool) -> Bool {
        let action = resolve(press, context(typing: typing))
        if !press.down {
            if let action { perform(action) }
            return heldKeys.remove(press.key) != nil
        }
        let handled = if let action { action == .swallowed || perform(action) } else { false }
        if handled { heldKeys.insert(press.key) }
        return handled
    }

    /// Does [action] as the pages shown do it, as a menu item does: true when one did.
    @discardableResult
    public func perform(_ action: ShortcutAction) -> Bool { handlers.reversed().contains { $0.handle(action) } }

    /// What the page that took the action last had to say of it, until [performReporting] reads it.
    private var reported: ShortcutReport?

    /// A page that took an action of the Speed Dial tells why it did nothing
    /// with it (AppActionRunResult's message: "Select an object first."), as
    /// the command's result, which the Speed Dial shows as a notification.
    public func report(_ text: OrcaText, error: Bool = false) {
        reported = ShortcutReport(text: text, error: error)
    }

    /// [perform], and what the page that took it reported; null when no page took it.
    public func performReporting(_ action: ShortcutAction) -> ShortcutOutcome? {
        reported = nil
        let done = perform(action)
        let report = reported
        reported = nil
        return done ? ShortcutOutcome(report: report) : nil
    }

    public func add(_ handler: ShortcutTarget) {
        handlers.append(handler)
    }

    public func remove(_ handler: ShortcutTarget) {
        if let index = handlers.firstIndex(where: { $0 === handler }) { handlers.remove(at: index) }
    }

    internal func setCanvasFocused(_ page: ShortcutPage, _ focused: Bool) {
        if focused { focusedCanvases.insert(page) } else { focusedCanvases.remove(page) }
    }
}

extension EnvironmentValues {
    /// LocalKeyboardShortcuts: the app's keyboard; null in previews and tests,
    /// where no key is handed over. The app's root provides it,
    /// `.environment(\.keyboardShortcuts, shortcuts)`.
    @Entry public var keyboardShortcuts: KeyboardShortcuts? = nil
}

/// [handle] does the shortcuts' actions while this is composed; the latest composed first.
///
/// iOS: a modifier, `.shortcutHandler { action in … }`: the keyboard takes the
/// handler as the view appears, and again at the end of its handlers when
/// `enabled` or the keyboard changes, and lets go of it as the view
/// disappears. The handler calls the latest `handle` the view gave, as
/// rememberUpdatedState keeps it.
public struct ShortcutHandler: ViewModifier {
    let enabled: Bool
    let handle: (ShortcutAction) -> Bool
    @Environment(\.keyboardShortcuts) private var shortcuts
    @State private var registration = ShortcutRegistration()

    public init(enabled: Bool = true, handle: @escaping (ShortcutAction) -> Bool) {
        self.enabled = enabled
        self.handle = handle
    }

    public func body(content: Content) -> some View {
        // rememberUpdatedState(handle): read when a key comes, so it need not wait for an update.
        let _ = (registration.current = handle)
        content
            // DisposableEffect(shortcuts, enabled)
            .onAppear { registration.register(shortcuts, enabled: enabled) }
            .onChange(of: RegistrationKey(shortcuts: shortcuts.map(ObjectIdentifier.init), enabled: enabled)) {
                registration.register(shortcuts, enabled: enabled)
            }
            .onDisappear { registration.unregister() }
    }
}

extension View {
    /// ShortcutHandler: `handle` does the shortcuts' actions while this view is shown.
    public func shortcutHandler(enabled: Bool = true, _ handle: @escaping (ShortcutAction) -> Bool) -> some View {
        modifier(ShortcutHandler(enabled: enabled, handle: handle))
    }
}

/// The keys of ShortcutHandler's DisposableEffect.
private struct RegistrationKey: Equatable {
    let shortcuts: ObjectIdentifier?
    let enabled: Bool
}

/// The handler ShortcutHandler's effect added, which calls the view's latest function.
@MainActor
private final class ShortcutRegistration {
    var current: (ShortcutAction) -> Bool = { _ in false }
    private var added: (shortcuts: KeyboardShortcuts, handler: ShortcutTarget)?

    /// The effect starts again: the handler added before goes, a new one is added while `enabled`.
    func register(_ shortcuts: KeyboardShortcuts?, enabled: Bool) {
        unregister()
        guard let shortcuts, enabled else { return }
        let handler = ShortcutTarget { [weak self] action in self?.current(action) ?? false }
        shortcuts.add(handler)
        added = (shortcuts, handler)
    }

    /// onDispose { shortcuts.remove(handler) }
    func unregister() {
        guard let added else { return }
        added.shortcuts.remove(added.handler)
        self.added = nil
    }
}

/// The 3D canvas of a page as a holder of the keyboard focus (GLCanvas3D's
/// wxGLCanvas): it takes the focus as the page shows and whenever the canvas
/// is pressed (on_mouse()'s SetFocus() on a button down), and while it holds
/// it, the canvas's navigation keys are its own.
///
/// iOS: the canvas's modifier, shortcutCanvas(_:), holds SwiftUI's focus for
/// it and tells the keyboard of the environment, which a function SwiftUI
/// calls to fill the page's @State cannot read.
@MainActor
@Observable
public final class ShortcutCanvas {
    internal let page: ShortcutPage

    /// The times requestFocus() asked for the focus, which the canvas's modifier gives its view.
    internal var focusRequests = 0

    internal init(page: ShortcutPage) {
        self.page = page
    }

    /// m_canvas->SetFocus(); nothing while the canvas is not laid out.
    public func requestFocus() {
        focusRequests += 1
    }
}

/// The canvas of the tab [page], which takes the focus as it shows.
///
/// iOS: the page keeps it in its state,
/// `@State private var shortcutCanvas = rememberShortcutCanvas(.prepare)`, as
/// rememberPlateViewCamera() is kept. The focus is taken as the canvas's
/// modifier appears, and the keyboard knows it is given up as the modifier
/// disappears: the effects of rememberShortcutCanvas() follow the canvas's view.
@MainActor
public func rememberShortcutCanvas(_ page: ShortcutPage) -> ShortcutCanvas {
    ShortcutCanvas(page: page)
}

extension View {
    /// Makes the canvas's root the focus target [canvas] stands for; the canvas's windows and fields lie inside it.
    ///
    /// iOS: the target is a view behind the canvas's content that the keyboard
    /// can focus, drawn without SwiftUI's focus effect: like Compose's
    /// focusTarget(), it holds the focus itself, and a field of the canvas's
    /// windows that takes it leaves the canvas without.
    public func shortcutCanvas(_ canvas: ShortcutCanvas) -> some View {
        modifier(ShortcutCanvasFocus(canvas: canvas))
    }
}

/// shortcutCanvas() and the effects of rememberShortcutCanvas().
private struct ShortcutCanvasFocus: ViewModifier {
    let canvas: ShortcutCanvas
    @Environment(\.keyboardShortcuts) private var shortcuts
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .background {
                Color.clear
                    .focusable()
                    .focusEffectDisabled()
                    .focused($focused)
                    .accessibilityHidden(true)
            }
            // onFocusChanged { canvas.shortcuts?.setCanvasFocused(canvas.page, it.isFocused) }
            .onChange(of: focused) { shortcuts?.setCanvasFocused(canvas.page, focused) }
            // canvas.requester.requestFocus()
            .onChange(of: canvas.focusRequests) { requestFocus() }
            // LaunchedEffect(canvas) { canvas.requestFocus() }
            // iOS: SwiftUI tells that the view appears again whenever it lays the
            // page out anew, as when a text field of the sidebar takes the keyboard
            // or a page over the workspace closes: the field being edited keeps
            // the focus then, which only the canvas asked for takes from it.
            .onAppear { requestFocus(fromField: false) }
            // DisposableEffect(canvas) { onDispose { shortcuts?.setCanvasFocused(page, false) } }
            .onDisappear { shortcuts?.setCanvasFocused(canvas.page, false) }
    }

    /// FocusRequester.requestFocus(), which takes the focus from a text field
    /// too (`fromField`). SwiftUI moves no focus from a text field (UIKit's
    /// first responder) to a view that types nothing: it lets the field go and
    /// focuses nothing. So a field lets go of the keyboard first, then the
    /// canvas takes it.
    private func requestFocus(fromField: Bool = true) {
        if focused { return }
        #if canImport(UIKit)
        if let field = FirstResponder.current, field is UITextInput {
            if !fromField { return }
            field.resignFirstResponder()
        }
        #endif
        focused = true
    }
}

#if canImport(UIKit)
/// UIKit's first responder, which an action sent to no target finds first.
@MainActor
private enum FirstResponder {
    static weak var found: UIResponder?

    static var current: UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.orcinusFindFirstResponder), to: nil, from: nil, for: nil)
        return found
    }
}

extension UIResponder {
    @objc fileprivate func orcinusFindFirstResponder() {
        FirstResponder.found = self
    }
}
#endif

/// The Prepare page tells the keyboard what its canvas shows, for as long as it is shown.
///
/// iOS: a modifier, `.reportCanvasShortcutState(state)`, which tells the
/// keyboard as the view appears and with each update (SideEffect), and puts
/// the default back as the view disappears (onDispose).
public struct ReportCanvasShortcutState: ViewModifier {
    let state: CanvasShortcutState
    @Environment(\.keyboardShortcuts) private var shortcuts
    @State private var report = CanvasStateReport()

    public init(state: CanvasShortcutState) {
        self.state = state
    }

    public func body(content: Content) -> some View {
        // SideEffect { shortcuts.prepareCanvas = state }
        let _ = report.report(state, to: shortcuts)
        content
            .onAppear { report.appear(state, to: shortcuts) }
            // DisposableEffect(shortcuts) { onDispose { shortcuts.prepareCanvas = CanvasShortcutState() } }
            .onDisappear { report.disappear() }
    }
}

extension View {
    /// ReportCanvasShortcutState: the keyboard knows what the Prepare page's canvas shows while this view is shown.
    public func reportCanvasShortcutState(_ state: CanvasShortcutState) -> some View {
        modifier(ReportCanvasShortcutState(state: state))
    }
}

/// The keyboard ReportCanvasShortcutState told, which DisposableEffect(shortcuts) puts back to the default.
@MainActor
private final class CanvasStateReport {
    private weak var told: KeyboardShortcuts?

    /// The view is shown: SwiftUI may build a view's body as it goes, which then reports nothing.
    private var shown = false

    func appear(_ state: CanvasShortcutState, to shortcuts: KeyboardShortcuts?) {
        shown = true
        report(state, to: shortcuts)
    }

    func report(_ state: CanvasShortcutState, to shortcuts: KeyboardShortcuts?) {
        guard shown else { return }
        // Another keyboard: the effect of the one told before is disposed.
        if told !== shortcuts { reset() }
        shortcuts?.prepareCanvas = state
        told = shortcuts
    }

    func disappear() {
        shown = false
        reset()
    }

    private func reset() {
        told?.prepareCanvas = CanvasShortcutState()
        told = nil
    }
}
