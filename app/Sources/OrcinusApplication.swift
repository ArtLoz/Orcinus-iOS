import CoreDesignSystem
import CoreUI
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
    @State private var container = AppContainer()

    init() {
        // What iOS tells of earlier runs, a crash of the engine among them.
        DiagnosticReports.shared.start()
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
                OrcinusApp(container: container)
                    // OrcaSlicer's own texts, such as its settings, come from its catalogue.
                    .orcaCatalog()
                    .orcinusTheme()
                    .orcaWindowLayout()
            }
        }
    }
}
