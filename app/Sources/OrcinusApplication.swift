import CoreDesignSystem
import CoreUI
import Domain
import SwiftUI

/// The app, as the Android version's OrcinusApplication and MainActivity: it
/// holds the composition root for the life of the process and shows the
/// workspace in OrcaSlicer's theme.
///
/// Launch arguments open the check screens of stage M0 instead:
/// -OrcinusIconGallery light|dark, -OrcinusComponents light|dark followed by
/// the preview to scroll to (chrome, sidebar, canvas, sliders, legend),
/// -OrcinusGLCheck, -OrcinusEngineCheck, -OrcinusMenuCheck.
@main
struct OrcinusApplication: App {
    @State private var container: AppContainer
    /// LocalToolpathsExport: the preview offers the File menu its toolpaths while it shows them.
    @State private var toolpathsExport: ToolpathsWriter?

    init() {
        // What iOS tells of earlier runs, a crash of the engine among them.
        DiagnosticReports.shared.start()
        let container = AppContainer()
        // The check screens run the engine themselves.
        let checkScreens: Set = ["-OrcinusIconGallery", "-OrcinusComponents", "-OrcinusGLCheck", "-OrcinusEngineCheck", "-OrcinusMenuCheck"]
        if !ProcessInfo.processInfo.arguments.contains(where: checkScreens.contains) {
            // The engine loads OrcaSlicer's profiles, which takes seconds on a
            // phone. It starts with the process, so the profiles are on their way
            // while the first screen is laid out; the UI waits for them anyway.
            container.traceIfAsked()
            container.startEngineEarly()
            // MainActivity: the engine's own messages follow the language the app shows.
            container.setEngineLanguage(
                EngineLanguage(catalog: orcaLanguageOf(appLocale()).catalog, calibrationCubeName: CoreUIStrings.calibrationCubeName)
            )
        }
        _container = State(initialValue: container)
    }

    var body: some Scene {
        WindowGroup {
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
                    OrcinusApp(container: container)
                }
                .environment(\.toolpathsExport, $toolpathsExport)
                // A document a page picks becomes a reference the app can open again.
                .environment(\.documentReference) { [container] url in container.documentReference(to: url) }
                // OrcaSlicer's own texts, such as its settings, come from its catalogue,
                // and those of its web pages, such as the Setup Wizard's, from text.js.
                .orcaCatalog()
                .orcaWebTexts()
                .orcinusTheme()
                .orcaWindowLayout()
            }
        }
    }
}
