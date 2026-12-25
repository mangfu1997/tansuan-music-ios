import SwiftUI
import AVFoundation

@main
struct TansuanMusicApp: App {
    @StateObject private var hub = PlayerHub.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(hub)
                .environmentObject(Prefs.shared)
                .preferredColorScheme(.dark)
                .onAppear { hub.start() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background || phase == .inactive {
                hub.prefs.lastPositionMs = hub.positionMs
            }
        }
    }
}
