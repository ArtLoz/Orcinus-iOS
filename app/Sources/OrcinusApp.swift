import SwiftUI

@main
struct OrcinusApp: App {
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-OrcinusIconGallery") {
                IconGalleryScreen(dark: ProcessInfo.processInfo.arguments.dropFirst(index + 1).first == "dark")
            } else if ProcessInfo.processInfo.arguments.contains("-OrcinusGLCheck") {
                GLCheckScreen(slicerEngine: container.slicerEngine, presetManager: container.presetManager)
            } else {
                EngineCheckScreen(slicerEngine: container.slicerEngine, presetManager: container.presetManager)
            }
        }
    }
}
