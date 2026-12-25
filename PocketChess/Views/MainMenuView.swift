import SwiftUI

struct MainMenuView: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        CenteredScreen(maxWidth: 440, spacing: 8) {
            hero
            Panel(padding: 8) {
                VStack(spacing: 6) {
                    MenuButton(title: "Play vs AI", icon: "cpu", prominent: true) {
                        session.open(.aiSetup)
                    }
                    MenuButton(title: "Pass & Play", icon: "person.2.fill") {
                        session.startLocalStandard()
                    }
                    MenuButton(title: "Power Chess", icon: "sparkles") {
                        session.open(.powerSetup)
                    }
                    MenuButton(title: "Direct Match", subtitle: "Two iPhones · no Wi-Fi or data", icon: "iphone.radiowaves.left.and.right") {
                        session.openNearbySetup()
                    }
                    MenuButton(title: "Host Match", subtitle: "Safari guest · Wi-Fi or hotspot", icon: "wifi") {
                        session.startHosting(mode: .standard)
                    }
                }
            }
            Panel(padding: 8) {
                VStack(spacing: 6) {
                    MenuButton(title: "Card Collection", icon: "rectangle.portrait.on.rectangle.portrait") {
                        session.open(.cards)
                    }
                    MenuButton(title: "Deck Builder", icon: "square.grid.2x2.fill") {
                        session.open(.deck)
                    }
                    MenuButton(title: "Settings", icon: "gearshape.fill") {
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
                .frame(height: 84)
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
