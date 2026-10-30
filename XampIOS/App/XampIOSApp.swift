import SwiftUI

@main
struct XampIOSApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = LibraryModel(enableSystemControls: ProcessInfo.processInfo.environment["XAMP_DISABLE_SYSTEM_CONTROLS"] != "1")

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.syncNowPlaying() }
                }
        }
    }
}
