import SwiftUI

@main
struct UmzugApp: App {
    @State private var lager = Lager()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            StartView()
                .environment(lager)
                .tint(Farbe.tinte)
        }
        .onChange(of: phase) { _, neu in if neu == .active { lager.aufwachen() } }
    }
}
