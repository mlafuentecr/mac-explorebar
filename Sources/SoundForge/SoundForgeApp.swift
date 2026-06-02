import SwiftUI

@main
struct SoundForgeApp: App {
    @StateObject private var store = OutputGroupStore()

    var body: some Scene {
        WindowGroup("Audio Control") {
            OutputGroupsWindow()
                .environmentObject(store)
        }
        .defaultSize(width: 1160, height: 760)

        MenuBarExtra("SoundForge", systemImage: "speaker.wave.3.fill") {
            MenuBarStatusView()
                .environmentObject(store)
        }
    }
}
