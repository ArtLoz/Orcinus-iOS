import CoreDesignSystem
import CoreUI
import SwiftUI

/// The app, as the Android version's OrcinusApplication and MainActivity: it
/// holds the composition root for the life of the process and shows the
/// workspace in OrcaSlicer's theme.
///
/// Launch arguments open the check screens of stage M0 instead:
/// -OrcinusIconGallery light|dark, -OrcinusComponents light|dark, -OrcinusGLCheck,
/// -OrcinusEngineCheck.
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
                OrcaComponentPreviews(dark: arguments.dropFirst(index + 1).first == "dark")
            } else if arguments.contains("-OrcinusGLCheck") {
                GLCheckScreen(slicerEngine: container.slicerEngine, presetManager: container.engine)
            } else if arguments.contains("-OrcinusEngineCheck") {
                EngineCheckScreen(slicerEngine: container.slicerEngine, presetManager: container.engine)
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
