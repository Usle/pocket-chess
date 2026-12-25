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
            Button {
                session.startHosting(mode: .power, whiteDeck: chosenDeck)
            } label: {
                Label("Host Match (Safari guest)", systemImage: "wifi")
            }
            .buttonStyle(GoldButtonStyle(prominent: false))
            Button {
                session.startDirectHosting(mode: .power, whiteDeck: chosenDeck)
            } label: {
                Label("Direct Match (two iPhones)", systemImage: "iphone.radiowaves.left.and.right")
            }
            .buttonStyle(GoldButtonStyle(prominent: false))
            .disabled(!session.nearbySupported)
            .opacity(session.nearbySupported ? 1 : 0.45)
            Text("You are White. In Host Match, the guest plays Black from Safari on Wi-Fi or a Personal Hotspot. In Direct Match, the other iPhone plays Black with this app and needs no network at all.")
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

// MARK: - Card collection

struct CardCollectionView: View {
    @EnvironmentObject var session: GameSession
    @State private var detail: PowerCard?
    private let columns = [GridItem(.adaptive(minimum: 72), spacing: 6)]

    var body: some View {
        CenteredScreen(maxWidth: 560, spacing: 7) {
            ScreenHeader(title: "Card Collection", subtitle: "Tap a card for its rules", trailing: "24") {
                session.backToMenu()
            }
            ForEach(PieceKind.allCases, id: \.self) { category in
                let cards = PowerCardCatalog.all.filter { $0.category == category }
                if !cards.isEmpty {
                    SectionTitle(text: "\(category.name) cards")
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(cards) { card in
                            Button {
                                Haptics.selection()
                                detail = card
                            } label: {
                                VStack(spacing: 2) {
                                    Image(card.assetName)
                                        .resizable()
                                        .interpolation(.high)
                                        .scaledToFit()
                                        .frame(height: 54)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                                    Text(card.name)
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(Theme.cream)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.6)
                                }
                                .padding(4)
                                .frame(maxWidth: .infinity)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel.opacity(0.60)))
                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.gold.opacity(0.16), lineWidth: 1))
                            }
                            .buttonStyle(PressScaleButtonStyle(scale: 0.95))
                        }
                    }
                }
            }
        }
        .sheet(item: $detail) { card in
            CardDetailSheet(card: card)
        }
    }
}

struct CardDetailSheet: View {
    let card: PowerCard
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            WalnutBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    Image(card.assetName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(maxHeight: 190)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
                    VStack(spacing: 2) {
                        Text(card.name)
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundStyle(Theme.gold)
                        Text("\(card.category.name) category · \(card.categoryTitle)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    Panel(padding: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            SectionTitle(text: "Text on the card")
                            Text(card.originalText)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.cream)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    Panel(padding: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            SectionTitle(text: "How it works in Pocket Chess")
                            Text(card.rulesText)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.cream.opacity(0.92))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button {
                        dismiss()
                    } label: {
                        Label("Close", systemImage: "xmark")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                }
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Deck builder

struct DeckBuilderView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var selection: [String] = []
    @State private var loaded = false
    private let columns = [GridItem(.adaptive(minimum: 72), spacing: 6)]

    var body: some View {
        CenteredScreen(maxWidth: 560, spacing: 7) {
            ScreenHeader(title: "Deck Builder", subtitle: "Pick exactly 6 different cards", trailing: "\(selection.count)/6") {
                session.backToMenu()
            }
            if !selection.isEmpty {
                selectedStrip
            }
            validationLine
            ForEach(PieceKind.allCases, id: \.self) { category in
                let cards = PowerCardCatalog.all.filter { $0.category == category }
                if !cards.isEmpty {
                    SectionTitle(text: "\(category.name) cards")
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(cards) { card in
                            cardCell(card)
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                Button {
                    saveDeck()
                } label: {
                    Label("Save Deck", systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(GoldButtonStyle())
                .disabled(selection.count != 6)
                .opacity(selection.count == 6 ? 1 : 0.5)
                if !settings.customDeck.isEmpty {
                    Button(role: .destructive) {
                        settings.customDeck = []
                        selection = []
                        Haptics.notify(.warning)
                    } label: {
                        Label("Clear", systemImage: "trash")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false))
                }
            }
        }
        .onAppear {
            if !loaded {
                selection = settings.customDeck
                loaded = true
            }
        }
    }

    private var selectedStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(selection, id: \.self) { cardID in
                    if let card = PowerCardCatalog.card(cardID) {
                        Button {
                            if let index = selection.firstIndex(of: cardID) {
                                selection.remove(at: index)
                                Haptics.selection()
                            }
                        } label: {
                            Image(card.assetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 40, height: 38)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Theme.gold)
                                        .background(Circle().fill(Theme.ink))
                                        .offset(x: 3, y: -3)
                                }
                        }
                        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity)
    }

    private var validationLine: some View {
        let count = selection.count
        let text: String
        if count < 6 {
            text = "Choose \(6 - count) more card\(6 - count == 1 ? "" : "s"). Tap a card to add or remove it."
        } else {
            text = "Deck is full (6 cards). Tap a selected card to remove it, or save your deck."
        }
        return Text(text)
            .font(.system(size: 9.5))
            .foregroundStyle(count == 6 ? Theme.success : Theme.muted)
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func cardCell(_ card: PowerCard) -> some View {
        let index = selection.firstIndex(of: card.id)
        let selected = index != nil
        return Button {
            if let index {
                selection.remove(at: index)
                Haptics.selection()
            } else if selection.count < 6 {
                selection.append(card.id)
                Haptics.impact(.light)
            } else {
                Haptics.notify(.warning)
            }
        } label: {
            VStack(spacing: 2) {
                Image(card.assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(card.name)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(4)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(selected ? Theme.gold.opacity(0.24) : Theme.panel.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.14), lineWidth: selected ? 1.6 : 1))
            .overlay(alignment: .topTrailing) {
                if let index {
                    Text("\(index + 1)")
                        .font(.system(size: 8, weight: .black))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Theme.gold))
                        .padding(5)
                }
            }
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.95))
        .animation(.easeOut(duration: 0.14), value: selected)
    }

    private func saveDeck() {
        guard PowerDeckBuilder.isValid(selection) else {
            Haptics.notify(.error)
            return
        }
        settings.customDeck = selection
        Haptics.notify(.success)
        session.open(.menu)
    }
}
