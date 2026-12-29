import SwiftUI

// MARK: - AI setup

struct AISetupView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var difficulty: AIDifficulty = .intermediate
    @State private var color: ChessColor = .white

    var body: some View {
        CenteredScreen(maxWidth: 440, spacing: 8) {
            ScreenHeader(title: "Play vs AI", subtitle: "Pick a level and your side") {
                session.backToMenu()
            }
            SectionTitle(text: "Difficulty")
            VStack(spacing: 5) {
                ForEach(AIDifficulty.allCases) { level in
                    difficultyRow(level)
                }
            }
            SectionTitle(text: "Your pieces")
            HStack(spacing: 8) {
                colorCard(.white, code: "wK")
                colorCard(.black, code: "bK")
            }
            Button {
                session.startAIGame(difficulty: difficulty, playerColor: color)
            } label: {
                Label("Start Game", systemImage: "play.fill")
            }
            .buttonStyle(GoldButtonStyle())
            .padding(.top, 2)
        }
    }

    private func difficultyRow(_ level: AIDifficulty) -> some View {
        let selected = difficulty == level
        return Button {
            difficulty = level
            Haptics.selection()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.footnote)
                    .foregroundStyle(selected ? Theme.gold : Theme.muted.opacity(0.45))
                Text(level.title)
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                Text(level.summary)
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
                    .frame(maxWidth: .infinity, alignment: .leading)
                StarRow(count: level.stars)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(selected ? AnyShapeStyle(Theme.panelGradient) : AnyShapeStyle(Theme.panel.opacity(0.55))))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.15), lineWidth: selected ? 1.4 : 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.98))
        .animation(.easeOut(duration: 0.15), value: selected)
    }

    private func colorCard(_ side: ChessColor, code: String) -> some View {
        let selected = color == side
        return Button {
            color = side
            Haptics.selection()
        } label: {
            HStack(spacing: 6) {
                Image(settings.pieceTheme.assetPrefix + code)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(side == .white ? "White" : "Black")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.cream)
                    Text(side == .white ? "Moves first" : "Moves second")
                        .font(.system(size: 8.5))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.gold)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? AnyShapeStyle(Theme.panelGradient) : AnyShapeStyle(Theme.panel.opacity(0.55))))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.15), lineWidth: selected ? 1.4 : 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.97))
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}

// MARK: - Power Chess setup

struct PowerSetupView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var useCustomDeck = false

    private var chosenDeck: [String]? {
        useCustomDeck && settings.hasCustomDeck ? settings.customDeck : nil
    }

    var body: some View {
        CenteredScreen(maxWidth: 440, spacing: 8) {
            ScreenHeader(title: "Power Chess", subtitle: "24 cards · 6 per player") {
                session.backToMenu()
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Label("Quick Play (balanced)", systemImage: "bolt.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.gold)
                    Text("Each player gets 6 random cards, one from each piece category. Every card can be used once per game.")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.cream.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(isOn: $useCustomDeck) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Use my custom deck")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.cream)
                            Text(settings.hasCustomDeck ? "Saved 6-card deck · opponent gets Quick Play cards" : "Save a 6-card deck in the Deck Builder first")
                                .font(.system(size: 9))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                    .tint(Theme.gold)
                    .disabled(!settings.hasCustomDeck)
                    if useCustomDeck && settings.hasCustomDeck {
                        HStack(spacing: 4) {
                            ForEach(settings.customDeck, id: \.self) { cardID in
                                if let card = PowerCardCatalog.card(cardID) {
                                    Image(card.assetName)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 34, height: 32)
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                }
                            }
                        }
                    }
                    Button {
                        session.open(.deck)
                    } label: {
                        Label(settings.hasCustomDeck ? "Edit Deck" : "Open Deck Builder", systemImage: "square.grid.2x2.fill")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                }
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("How a Power turn works", systemImage: "sparkles")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.gold)
                    bullet("Play one card or make a normal chess move. Prompts below the board show what to tap.")
                    bullet("Walls, protection and shields last until the opponent finishes their next turn. Tap Cancel to take a card back.")
                    bullet("Kings can never be captured. Checkmate and stalemate always apply.")
                }
            }
            Button {
                session.startLocalPower(customDeck: chosenDeck)
            } label: {
                Label("Start Pass & Play", systemImage: "person.2.fill")
            }
            .buttonStyle(GoldButtonStyle())
            HStack(spacing: 6) {
                Button {
                    session.startHosting(mode: .power, whiteDeck: chosenDeck)
                } label: {
                    Label("Host Match", systemImage: "wifi")
                }
                .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                Button {
                    session.startDirectHosting(mode: .power, whiteDeck: chosenDeck)
                } label: {
                    Label("Direct Match", systemImage: "iphone.radiowaves.left.and.right")
                }
                .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                .disabled(!session.nearbySupported)
                .opacity(session.nearbySupported ? 1 : 0.45)
            }
            Text("You are White. Host Match: the guest plays Black from Safari on Wi-Fi or a Personal Hotspot. Direct Match: the other iPhone plays Black with this app and needs no network.")
                .font(.system(size: 9))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            useCustomDeck = settings.hasCustomDeck
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle()
                .fill(Theme.gold)
                .frame(width: 3, height: 3)
                .padding(.top, 4)
            Text(text)
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.cream.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Card detail sheet

/// Card inspector: a big, close look at one Power Card, its printed text and
/// the exact rule used in the app. Used from the card collection, the deck
/// builder and the Power hand in a match.
struct CardDetailSheet: View {
    let card: PowerCard
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            WalnutBackground()
            GeometryReader { geometry in
                let width = min(420, max(1, geometry.size.width - 24))
                let maxHeight = max(1, geometry.size.height - 16)
                ScaledFit(width: width, maxHeight: maxHeight) {
                    VStack(spacing: 7) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(card.name)
                                    .font(.system(size: 17, weight: .black, design: .rounded))
                                    .foregroundStyle(Theme.cream)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.65)
                                Text("\(card.category.name) category · \(card.categoryTitle)")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(Theme.gold)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 2)
                            PillButton(title: "Close", icon: "xmark", height: 28) {
                                dismiss()
                            }
                        }
                        Image(card.assetName)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .frame(maxWidth: 272, maxHeight: 250)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.gold.opacity(0.5), lineWidth: 1.2))
                            .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
                            .accessibilityLabel("\(card.name) card art")
                        Panel(padding: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                SectionTitle(text: "Text on the card")
                                Text(card.originalText)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.cream)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Panel(padding: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                SectionTitle(text: "How it works in Pocket Chess")
                                Text(card.rulesText)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.cream.opacity(0.92))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .center)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
