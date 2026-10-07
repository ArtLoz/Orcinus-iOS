import SwiftUI

@main
struct OrcinusApp: App {
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            EngineCheckScreen(slicerEngine: container.slicerEngine, presetManager: container.presetManager)
        }
    }
}
