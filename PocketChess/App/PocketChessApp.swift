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
    @EnvironmentObject var settings: AppSettings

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
            case .nearbySetup:
                NearbySetupView()
            case .nearbyHostLobby:
                NearbyHostLobbyView()
            case .nearbyGuest:
                NearbyGuestView(guest: session.nearbyGuest)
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
        .animation(settings.motionEnabled ? .easeInOut(duration: 0.22) : nil, value: session.screen)
        .onAppear {
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let index = args.firstIndex(of: "-pcScreen"), index + 1 < args.count {
                session.applyPreviewScreen(args[index + 1])
            }
            #endif
        }
        .onChange(of: session.screen) { _, newValue in
            SoundManager.shared.duckMusic(newValue == .game, volume: AppSettings.shared.soundVolume)
        }
    }
}
