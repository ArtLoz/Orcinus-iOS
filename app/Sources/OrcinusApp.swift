import SwiftUI

@main
struct OrcinusApp: App {
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.arguments.contains("-OrcinusGLCheck") {
                GLCheckScreen(slicerEngine: container.slicerEngine, presetManager: container.presetManager)
            } else {
                EngineCheckScreen(slicerEngine: container.slicerEngine, presetManager: container.presetManager)
            }
        }
    }
}
