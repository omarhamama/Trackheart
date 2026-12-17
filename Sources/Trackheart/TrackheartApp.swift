import SwiftUI

@main
struct TrackheartApp: App {
    @State private var model = HeartModel()

    var body: some Scene {
        Window("Trackheart", id: "main") {
            ContentView(model: model)
                .environment(\.layoutDirection, .app)
                .environment(\.locale, .app)
                .task { await model.run() }
                .task { await model.restartAfterWake() }
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 680, height: 480)
    }
}
