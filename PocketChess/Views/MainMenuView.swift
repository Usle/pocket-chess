import SwiftUI

struct MainMenuView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        ZStack {
            WalnutBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    hero
                    Panel {
                        VStack(spacing: 10) {
                            MenuButton(title: "Play vs AI", subtitle: "Five difficulty levels, from Beginner to Expert", icon: "cpu", prominent: true) {
                                session.open(.aiSetup)
                            }
                            MenuButton(title: "Pass & Play", subtitle: "Standard chess on one iPhone, with undo", icon: "person.2.fill") {
                                session.startLocalStandard()
                            }
                            MenuButton(title: "Power Chess", subtitle: "24 wild cards · pass & play or host online", icon: "sparkles") {
                                session.open(.powerSetup)
                            }
                            MenuButton(title: "Host Match", subtitle: "Standard chess · a friend joins from Safari by QR", icon: "wifi") {
                                session.startHosting(mode: .standard)
                            }
                        }
                    }
                    Panel {
                        VStack(spacing: 10) {
                            MenuButton(title: "Card Collection", subtitle: "All 24 Power Cards and how they work", icon: "rectangle.portrait.on.rectangle.portrait") {
                                session.open(.cards)
                            }
                            MenuButton(title: "Deck Builder", subtitle: settings.hasCustomDeck ? "Custom deck saved · 6 cards" : "Choose 6 cards for Power Chess", icon: "square.grid.2x2.fill") {
                                session.open(.deck)
                            }
                            MenuButton(title: "Settings", subtitle: "Board, pieces, effects, audio, haptics, host port", icon: "gearshape.fill") {
                                session.open(.settings)
                            }
                        }
                    }
                    Text("Pocket Chess 1.1.0 · Offline-first · No account, no ads, no internet needed")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 14)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 0) {
            Image("menu_hero")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 5) {
                Text("POCKET CHESS")
                    .font(.system(size: 30, weight: .black, design: .serif))
                    .foregroundStyle(Theme.gold)
                    .shadow(color: .black.opacity(0.55), radius: 3, y: 2)
                Text("Classic chess, a five-level AI and 24 wild Power Cards — all in your pocket.")
                    .font(.footnote)
                    .foregroundStyle(Theme.cream.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.panel.opacity(0.92))
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Theme.gold.opacity(0.45), lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
    }
}
