// The app's process and its windows: the Android version's OrcinusApplication
// and MainActivity.
//
// iOS: the app runs UIKit's life cycle rather than SwiftUI's App. SwiftUI's
// App makes an application object of a class of its own, which neither
// NSPrincipalClass nor anything else replaces, and only the application object
// sees every key before the text fields and SwiftUI's views do, as Android's
// activity sees it in dispatchKeyEvent(). So main() has UIApplicationMain make
// an OrcinusApplication, whose delegate gives each window's scene an
// OrcinusScene; the scene shows the SwiftUI content MainActivity sets
// (OrcinusRoot) in a hosting controller, and gives it the scene's phase,
// which SwiftUI gives the views of its own scenes alone.

import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import SwiftUI
import UIKit

/// The app, as the Android version's OrcinusApplication: it holds the
/// composition root for the life of the process, so windows are made again
/// without reconnecting to the engine.
///
/// iOS: UIKit's application object, which every event reaches first: a key
/// goes to OrcaSlicer's shortcuts of the window it is pressed in before any
/// view takes it (MainActivity.dispatchKeyEvent()), and the main menu lists
/// the shortcuts (MainActivity.onProvideKeyboardShortcuts()).
@main
final class OrcinusApplication: UIApplication {
    /// The composition root, which the windows share.
    private(set) lazy var container = AppContainer()

    /// The catalogue the content shows OrcaSlicer's texts in, for iPadOS's list of the shortcuts.
    var catalog = OrcaCatalog.empty {
        didSet {
            if catalog !== oldValue { UIMenuSystem.main.setNeedsRebuild() }
        }
    }

    /// A key goes on to the views, which the key commands of the shortcuts' list keep out of.
    private var keyPassing = false

    static func main() {
        _ = UIApplicationMain(
            CommandLine.argc,
            CommandLine.unsafeArgv,
            NSStringFromClass(OrcinusApplication.self),
            NSStringFromClass(OrcinusAppDelegate.self)
        )
    }

    /// onCreate(). The engine starts with the window (OrcinusScene, as
    /// MainActivity), not here: iOS also launches the app in the background,
    /// for a background session's events, which need no engine.
    fileprivate func onCreate() {
        // What iOS tells of earlier runs, a crash of the engine among them.
        DiagnosticReports.shared.start()
        // The check screens run the engine themselves.
        if OrcinusRoot.checkScreenShown { return }
        container.traceIfAsked()
    }

    /// The keys go to the shortcuts of the window they are pressed in first
    /// (OrcinusScene.dispatchKeyEvent()): a key a page does goes no further,
    /// any other one on to the views.
    override func sendEvent(_ event: UIEvent) {
        guard let presses = event as? UIPressesEvent else {
            super.sendEvent(event)
            return
        }
        if dispatchPresses(presses) { return }
        // The key goes on to the views; UIKit matches the main menu's key commands on its way.
        keyPassing = true
        defer { keyPassing = false }
        super.sendEvent(event)
    }

    /// Each key that went down or up, to the shortcuts of its window; true when a page took one.
    private func dispatchPresses(_ event: UIPressesEvent) -> Bool {
        var taken = false
        for press in event.allPresses {
            guard let keyPress = press.toKeyPress(), let scene = scene(of: press.window) else { continue }
            if scene.dispatchKeyEvent(keyPress) { taken = true }
        }
        return taken
    }

    /// The scene of `window`, or of the key window for none.
    private func scene(of window: UIWindow?) -> OrcinusScene? {
        let window = window ?? connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .keyWindow
        return window?.windowScene?.delegate as? OrcinusScene
    }

    /// onProvideKeyboardShortcuts(): iPadOS's list of the app's shortcuts, which
    /// a held ⌘ shows, KBShortcutsDialog's pages; they come before the Window menu.
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        // The menus of rich text and of the find panel, which the app has neither
        // of, would keep ⌘I, ⌘G and ⇧⌘G, which are OrcaSlicer's, out of the list.
        for menu in [UIMenu.Identifier.format, .find] where builder.menu(for: menu) != nil {
            builder.remove(menu: menu)
        }
        let groups = systemShortcutGroups(catalog, action: #selector(performKeyboardShortcut(_:)), besides: builder.menu(for: .root))
        if builder.menu(for: .window) != nil {
            for group in groups { builder.insertSibling(group, beforeMenu: .window) }
        } else {
            builder.replaceChildren(ofMenu: .root) { $0 + groups }
        }
    }

    /// A key command chosen from the list: its keys go down and up in the key
    /// window, as if they were pressed.
    @objc func performKeyboardShortcut(_ command: UIKeyCommand) {
        guard let press = command.shortcutPress, let scene = scene(of: nil) else { return }
        _ = scene.dispatchKeyEvent(press)
        var release = press
        release.down = false
        _ = scene.dispatchKeyEvent(release)
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        // A key that was pressed has been to the shortcuts already: the list's key commands are for
        // its keys chosen from it. A command nothing performs leaves its key to the views, a text field's too.
        if action == #selector(performKeyboardShortcut(_:)) { return !keyPassing }
        return super.canPerformAction(action, withSender: sender)
    }
}

/// The application's delegate: the start of the process, and the scene each window is given.
final class OrcinusAppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        NotificationCenter.default.addObserver(self, selector: #selector(sceneWillConnect(_:)), name: UIScene.willConnectNotification, object: nil)
        return true
    }

    /// A window the app had before it ran UIKit's life cycle comes back with the
    /// scene delegate of SwiftUI's App, which iOS keeps with the window's session
    /// and which shows nothing: the scene becomes the app's own as it connects.
    ///
    /// The app's windows alone: the keyboard has a window scene of its own
    /// (_UIKeyboardWindowScene), which connects as it first comes up. Taken for
    /// a window of the app, it got a second workspace with view models of its
    /// own, which ended what the shared use cases had open for the one shown:
    /// the measuring tool's session, so "Edit to scale" scaled nothing.
    @objc private func sceneWillConnect(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene, scene.session.role == .windowApplication, !(scene.delegate is OrcinusScene) else { return }
        let delegate = OrcinusScene()
        scene.delegate = delegate
        delegate.connect(scene)
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        (application as? OrcinusApplication)?.onCreate()
        return true
    }

    /// An upload of the background session ended while the app was suspended
    /// or not running (NetworkWork.swift): the session hands its events to the
    /// app, which tells the system once they are delivered.
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        AppGcodeSender.backgroundUploads.handleEvents { completionHandler() }
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = OrcinusScene.self
        return configuration
    }
}

/// A window of the app, as the Android version's MainActivity: it shows the
/// workspace in OrcaSlicer's theme, and hands every key pressed in it to
/// OrcaSlicer's shortcuts first.
///
/// iOS: the delegate of the window's scene, which keeps the window and the
/// shortcuts for the scene's life.
final class OrcinusScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    /// OrcaSlicer's shortcuts, which the window hands every key to first, as MainFrame's wxEVT_CHAR_HOOK takes it.
    private let shortcuts = KeyboardShortcuts(resolve: ResolveShortcutUseCase().callAsFunction)

    /// The scene's phase, which the content's views read as a SwiftUI scene's.
    private let phase = ScenePhaseValue()

    /// The files handed over that the workspace has not taken yet.
    private let openedDocuments = OpenedDocuments()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let windowScene = scene as? UIWindowScene { connect(windowScene, urlContexts: connectionOptions.urlContexts) }
    }

    /// onNewIntent(): files opened with the app or shared with it while the window is up.
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        takeDocuments(URLContexts)
    }

    /// setContent(): the window of the scene shows the content. The files
    /// [urlContexts] hands over, which the app was launched to open, are taken
    /// as the window is built (takeDocuments(intent) of onCreate()).
    func connect(_ scene: UIWindowScene, urlContexts: Set<UIOpenURLContext> = []) {
        guard let application = UIApplication.shared as? OrcinusApplication else { return }
        defer { takeDocuments(urlContexts) }
        guard window == nil else { return }
        // Windows another scene delegate made before this one took the scene.
        for other in scene.windows { other.isHidden = true }
        // MainActivity's singleTask: a file another app opens or shares comes to a window the app
        // has, as the desktop app keeps one window, where iPadOS would make a window of its own for it.
        scene.activationConditions.prefersToActivateForTargetContentIdentifierPredicate = NSPredicate(value: true)
        // iOS: the documents of the launch argument -OrcinusOpen, which the simulator's scenarios open their models with.
        openedDocuments.value = OrcinusRoot.launchDocuments(application.container)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: OrcinusRoot(container: application.container, shortcuts: shortcuts, phase: phase, documents: openedDocuments)
        )
        self.window = window
        window.makeKeyAndVisible()
        if scene.activationState == .foregroundActive { phase.value = .active }
        // The check screens run the engine themselves.
        if OrcinusRoot.checkScreenShown { return }
        // MainActivity: the profiles load while the first screen is laid out; the UI waits for them anyway.
        application.container.startEngineEarly()
        // MainActivity: the splash screen stays while the engine starts.
        SplashScreen.keepWhileEngineStarts(over: scene, container: application.container)
        // MainActivity: the engine's own messages follow the language the app shows.
        application.container.setEngineLanguage(
            EngineLanguage(catalog: orcaLanguageOf(appLocale()).catalog, calibrationCubeName: CoreUIStrings.calibrationCubeName)
        )
    }

    /// takeDocuments(): the files another app opens with the app ("Open in",
    /// a file of the Files app it is chosen for) or shares with it (the share
    /// sheet's copy to the app), which the workspace loads as the desktop app
    /// loads files handed over to it (GUI_App::MacOpenFiles()).
    ///
    /// iOS: a file opened in place comes with its access, which the reference
    /// the app makes of it keeps (AppDocumentAccess); one copied for the app
    /// lies in its Documents/Inbox. A URL that is no file's is none of them.
    private func takeDocuments(_ contexts: Set<UIOpenURLContext>) {
        guard let application = UIApplication.shared as? OrcinusApplication else { return }
        // The set has no order: the files go by their names, as a picker lists them.
        let urls = contexts.map(\.url).filter(\.isFileURL).sorted { $0.lastPathComponent < $1.lastPathComponent }
        if !urls.isEmpty { openedDocuments.value = urls.map { application.container.documentReference(to: $0) } }
    }

    func sceneDidBecomeActive(_ scene: UIScene) { phase.value = .active }

    func sceneWillResignActive(_ scene: UIScene) { phase.value = .inactive }

    func sceneWillEnterForeground(_ scene: UIScene) { phase.value = .inactive }

    func sceneDidEnterBackground(_ scene: UIScene) { phase.value = .background }

    /// Every key goes to OrcaSlicer's shortcuts before the views, as the char
    /// hook of MainFrame takes it before the focused control: a key a page
    /// does goes no further, any other one on to the views. The window's own
    /// dialogs take their keys themselves. A text field being edited
    /// (onCheckIsTextEditor()) keeps the keys but MainFrame's.
    ///
    /// iOS: the application object hands over the window's keys as it gets
    /// them (sendEvent(_:)). A sheet or an alert stands in the window, where an
    /// Android dialog has a window of its own: while the window presents one,
    /// it takes the keys that go down. A key let go still comes here, as the
    /// one a page took may be let go over the sheet it opened ("?"), and is
    /// the page's until then. The field being edited is the first responder,
    /// a UITextInput.
    func dispatchKeyEvent(_ press: CoreModel.KeyPress) -> Bool {
        if press.down && window?.rootViewController?.presentedViewController != nil { return false }
        return shortcuts.dispatch(press, typing: FirstResponder.current is UITextInput)
    }
}

/// The phase of a window's scene.
@MainActor
@Observable
final class ScenePhaseValue {
    var value: ScenePhase = .inactive
}

/// MainActivity's openedDocuments: the files handed over to a window that its
/// workspace has not taken yet.
@MainActor
@Observable
final class OpenedDocuments {
    var value: [ExternalDocumentReference] = []
}

/// MainActivity's content: the workspace in OrcaSlicer's theme, with the
/// window's shortcuts and OrcaSlicer's catalogue.
///
/// Launch arguments open the check screens of stage M0 instead:
/// -OrcinusIconGallery light|dark, -OrcinusComponents light|dark followed by
/// the preview to scroll to (chrome, sidebar, canvas, sliders, legend),
/// -OrcinusGLCheck, -OrcinusEngineCheck, -OrcinusMenuCheck.
struct OrcinusRoot: View {
    let container: AppContainer
    let shortcuts: KeyboardShortcuts
    let phase: ScenePhaseValue
    /// MainActivity's documents another app handed over, which the workspace
    /// opens once a printer is set up.
    let documents: OpenedDocuments
    /// LocalToolpathsExport: the preview offers the File menu its toolpaths while it shows them.
    @State private var toolpathsExport: ToolpathsWriter?

    /// The paths after -OrcinusOpen, up to the next argument, for the first window alone.
    /// A path from ~ is one of the app's own container, whose name on a device nobody knows.
    @MainActor
    static func launchDocuments(_ container: AppContainer) -> [ExternalDocumentReference] {
        if launchDocumentsTaken { return [] }
        launchDocumentsTaken = true
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-OrcinusOpen") else { return [] }
        return arguments.dropFirst(index + 1)
            .prefix { !$0.hasPrefix("-") }
            .map { container.documentReference(to: URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)) }
    }

    @MainActor private static var launchDocumentsTaken = false

    /// A check screen shows instead of the workspace.
    static var checkScreenShown: Bool {
        let checkScreens: Set = ["-OrcinusIconGallery", "-OrcinusComponents", "-OrcinusGLCheck", "-OrcinusEngineCheck", "-OrcinusMenuCheck"]
        return ProcessInfo.processInfo.arguments.contains(where: checkScreens.contains)
    }

    var body: some View {
        content
            .environment(\.scenePhase, phase.value)
    }

    @ViewBuilder
    private var content: some View {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-OrcinusIconGallery") {
            IconGalleryScreen(dark: arguments.dropFirst(index + 1).first == "dark")
        } else if let index = arguments.firstIndex(of: "-OrcinusComponents") {
            let options = arguments.dropFirst(index + 1)
            OrcaComponentPreviews(
                dark: options.first == "dark",
                section: options.dropFirst().first.flatMap(OrcaComponentPreviews.Section.init(rawValue:))
            )
        } else if arguments.contains("-OrcinusGLCheck") {
            GLCheckScreen(slicerEngine: container.checkScreensEngine, presetManager: container.checkScreensEngine)
        } else if arguments.contains("-OrcinusEngineCheck") {
            EngineCheckScreen(slicerEngine: container.checkScreensEngine, presetManager: container.checkScreensEngine)
        } else if arguments.contains("-OrcinusMenuCheck") {
            MenuCheckScreen().orcinusTheme()
        } else {
            // The notifications' close button, "More" and minimize button in the app's language.
            ProvideOrcaNotificationLabels {
                OrcinusApp(container: container, openedDocuments: documents.value, onDocumentsTaken: { documents.value = [] })
            }
            .environment(\.toolpathsExport, $toolpathsExport)
            .environment(\.keyboardShortcuts, shortcuts)
            // ColorPickerDialog keeps its favorites in OrcaSlicer.conf.
            .environment(\.colorPickerStore, container.colorPickerPreferences)
            // A document a page picks becomes a reference the app can open again.
            .environment(\.documentReference) { [container] url in container.documentReference(to: url) }
            // SideEffect { catalog = orcaCatalog }: iPadOS's list of the shortcuts in the content's language.
            .modifier(ShortcutListCatalog())
            // OrcaSlicer's own texts, such as its settings and its pages', come from its catalogue.
            .orcaCatalog()
            .orcinusTheme()
            .orcaWindowLayout()
        }
    }
}

/// Gives the application the catalogue of the content, for iPadOS's list of the shortcuts.
private struct ShortcutListCatalog: ViewModifier {
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.onChange(of: ObjectIdentifier(catalog), initial: true) {
            (UIApplication.shared as? OrcinusApplication)?.catalog = catalog
        }
    }
}

/// UIKit's first responder, which an action sent to no target finds first.
@MainActor
private enum FirstResponder {
    static weak var found: UIResponder?

    static var current: UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.orcinusFindKeyResponder), to: nil, from: nil, for: nil)
        return found
    }
}

extension UIResponder {
    @objc fileprivate func orcinusFindKeyResponder() {
        FirstResponder.found = self
    }
}
