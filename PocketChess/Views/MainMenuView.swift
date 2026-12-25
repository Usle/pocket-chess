import SwiftUI

struct MainMenuView: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        CenteredScreen(maxWidth: 460, spacing: 8) {
            hero
            Panel(padding: 8) {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        MenuTile(title: "Play vs AI", subtitle: "5 AI levels", icon: "cpu", prominent: true) {
                            session.open(.aiSetup)
                        }
                        MenuTile(title: "Pass & Play", subtitle: "One iPhone", icon: "person.2.fill") {
                            session.startLocalStandard()
                        }
                    }
                    HStack(spacing: 6) {
                        MenuTile(title: "Power Chess", subtitle: "24 cards", icon: "sparkles") {
                            session.open(.powerSetup)
                        }
                        MenuTile(title: "Direct Match", subtitle: "No Wi-Fi or data", icon: "iphone.radiowaves.left.and.right") {
                            session.openNearbySetup()
                        }
                    }
                    MenuButton(title: "Host Match", subtitle: "Safari guest · Wi-Fi or hotspot", icon: "wifi") {
                        session.startHosting(mode: .standard)
                    }
                }
            }
            Panel(padding: 8) {
                HStack(spacing: 6) {
                    MenuTile(title: "Cards", icon: "rectangle.portrait.on.rectangle.portrait", compact: true) {
                        session.open(.cards)
                    }
                    MenuTile(title: "Deck", icon: "square.grid.2x2.fill", compact: true) {
                        session.open(.deck)
                    }
                    MenuTile(title: "Settings", icon: "gearshape.fill", compact: true) {
                        session.open(.settings)
                    }
                }
            }
            Text("Pocket Chess 1.3.0 · Offline · No account, no ads")
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.muted)
        }
    }

    private var hero: some View {
        VStack(spacing: 0) {
            Image("menu_hero")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 74)
                .clipped()
            HStack(spacing: 6) {
                Text("POCKET CHESS")
                    .font(.system(size: 19, weight: .black, design: .serif))
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                Spacer(minLength: 2)
                Text("Chess · AI · Power Cards")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.panel.opacity(0.92))
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.gold.opacity(0.42), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.40), radius: 8, y: 4)
    }
}
