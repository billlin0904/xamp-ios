import SwiftUI

@main
struct XampIOSApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = LibraryModel(enableSystemControls: ProcessInfo.processInfo.environment["XAMP_DISABLE_SYSTEM_CONTROLS"] != "1")

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task(id: scenePhase) {
                    if scenePhase == .active {
                        model.intro.playIfNeeded(enabled: !model.isPlaying && ProcessInfo.processInfo.environment["XAMP_DISABLE_SYSTEM_CONTROLS"] != "1")
                        model.syncNowPlaying()
                        await model.refreshAlbumMetadata()
                    } else { model.intro.stop() }
                }
        }
    }
}
