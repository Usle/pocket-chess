import SwiftUI

@main
struct PocketChessApp: App {
    @StateObject private var settings = AppSettings.shared
    @StateObject private var session = GameSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(session)
                .preferredColorScheme(.dark)
                .onAppear {
                    settings.refreshMusic()
                }
                .onChange(of: settings.musicEnabled) { _, newValue in
                    SoundManager.shared.refreshMusic(enabled: newValue, volume: settings.soundVolume)
                }
                .onChange(of: settings.soundVolume) { _, newValue in
                    SoundManager.shared.refreshMusic(enabled: settings.musicEnabled, volume: newValue)
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        ZStack {
            switch session.screen {
            case .menu:
                MainMenuView()
            case .aiSetup:
                AISetupView()
            case .powerSetup:
                PowerSetupView()
            case .hostLobby:
                HostLobbyView()
            case .game:
                GameView()
            case .cards:
                CardCollectionView()
            case .deck:
                DeckBuilderView()
            case .settings:
                SettingsView()
            }
        }
        .animation(.easeInOut(duration: 0.22), value: session.screen)
        .onChange(of: session.screen) { _, newValue in
            SoundManager.shared.duckMusic(newValue == .game, volume: AppSettings.shared.soundVolume)
        }
    }
}
