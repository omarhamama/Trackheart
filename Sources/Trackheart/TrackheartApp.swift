import SwiftUI

@main
struct TrackheartApp: App {
    @State private var model = HeartModel()

    var body: some Scene {
        Window("Trackheart", id: "main") {
            ContentView(model: model)
                .appLanguage()
                .task { await model.run() }
                .task { await model.restartAfterWake() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    model.finishReading()
                }
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 680, height: 480)
    }
}
