import SwiftUI

// MARK: - AI setup

struct AISetupView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var difficulty: AIDifficulty = .intermediate
    @State private var color: ChessColor = .white

    var body: some View {
        ZStack {
            WalnutBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    ScreenHeader(title: "Play vs AI", subtitle: "Pick a level and your side") {
                        session.backToMenu()
                    }
                    SectionTitle(text: "Difficulty")
                    ForEach(AIDifficulty.allCases) { level in
                        difficultyRow(level)
                    }
                    SectionTitle(text: "Your pieces")
                    HStack(spacing: 12) {
                        colorCard(.white, code: "wK")
                        colorCard(.black, code: "bK")
                    }
                    Button {
                        session.startAIGame(difficulty: difficulty, playerColor: color)
                    } label: {
                        Label("Start Game", systemImage: "play.fill")
                    }
                    .buttonStyle(GoldButtonStyle())
                    .padding(.top, 4)
                }
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
    }

    private func difficultyRow(_ level: AIDifficulty) -> some View {
        let selected = difficulty == level
        return Button {
            difficulty = level
            Haptics.selection()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(level.title)
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundStyle(Theme.cream)
                        Spacer()
                        StarRow(count: level.stars)
                    }
                    Text(level.summary)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Theme.gold : Theme.muted.opacity(0.45))
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(selected ? AnyShapeStyle(Theme.panelGradient) : AnyShapeStyle(Theme.panel.opacity(0.55))))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.16), lineWidth: selected ? 1.6 : 1))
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
            VStack(spacing: 6) {
                Image(settings.pieceTheme.assetPrefix + code)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 52)
                Text(side == .white ? "White" : "Black")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.cream)
                Text(side == .white ? "Moves first" : "Moves second")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.gold)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(selected ? AnyShapeStyle(Theme.panelGradient) : AnyShapeStyle(Theme.panel.opacity(0.55))))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.16), lineWidth: selected ? 1.6 : 1))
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
        ZStack {
            WalnutBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    ScreenHeader(title: "Power Chess", subtitle: "24 cards · every card is validated by the host") {
                        session.backToMenu()
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Quick Play (balanced)", systemImage: "bolt.fill")
                                .font(.headline)
                                .foregroundStyle(Theme.gold)
                            Text("Each player gets 6 random cards: one from each piece category (King, Rook, Queen, Bishop, Knight, Pawn). Both players get the same spread of categories. Each card can be used once per game.")
                                .font(.footnote)
                                .foregroundStyle(Theme.cream.opacity(0.9))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle(isOn: $useCustomDeck) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Use my custom deck")
                                        .font(.headline)
                                        .foregroundStyle(Theme.cream)
                                    Text(settings.hasCustomDeck ? "Your saved deck has 6 cards. The opponent gets Quick Play cards." : "Save a 6-card deck first in the Deck Builder.")
                                        .font(.caption)
                                        .foregroundStyle(Theme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .tint(Theme.gold)
                            .disabled(!settings.hasCustomDeck)

                            if useCustomDeck && settings.hasCustomDeck {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(settings.customDeck, id: \.self) { cardID in
                                            if let card = PowerCardCatalog.card(cardID) {
                                                Image(card.assetName)
                                                    .resizable()
                                                    .scaledToFit()
                                                    .frame(width: 46, height: 62)
                                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                            }
                                        }
                                    }
                                }
                            }

                            Button {
                                session.open(.deck)
                            } label: {
                                Label(settings.hasCustomDeck ? "Edit Deck" : "Open Deck Builder", systemImage: "square.grid.2x2.fill")
                            }
                            .buttonStyle(GoldButtonStyle(prominent: false))
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("How a Power turn works", systemImage: "sparkles")
                                .font(.headline)
                                .foregroundStyle(Theme.gold)
                            bullet("On your turn you may play one card from your hand, or make a normal chess move.")
                            bullet("Some cards replace your move; others give you a second action. Prompts at the bottom of the board tell you what to tap.")
                            bullet("Walls, protection and shields last until your opponent finishes their next turn. When a card is waiting for a target you can tap Cancel to take it back.")
                            bullet("Checkmate, stalemate and king safety always apply. Kings can never be captured.")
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
                        Label("Host Online Match", systemImage: "wifi")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false))

                    Text("You are White. In an online match, your guest plays Black from Safari.")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .onAppear {
            useCustomDeck = settings.hasCustomDeck
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(Theme.gold).frame(width: 5, height: 5).padding(.top, 5)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.cream.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Card collection

struct CardCollectionView: View {
    @EnvironmentObject var session: GameSession
    @State private var detail: PowerCard?
    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 10)]

    var body: some View {
        ZStack {
            WalnutBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    ScreenHeader(title: "Card Collection", subtitle: "24 Power Cards from the original reference sheet", trailing: "24") {
                        session.backToMenu()
                    }
                    ForEach(PieceKind.allCases, id: \.self) { category in
                        let cards = PowerCardCatalog.all.filter { $0.category == category }
                        if !cards.isEmpty {
                            SectionTitle(text: "\(category.name) cards")
                            LazyVGrid(columns: columns, spacing: 10) {
                                ForEach(cards) { card in
                                    Button {
                                        Haptics.selection()
                                        detail = card
                                    } label: {
                                        VStack(spacing: 5) {
                                            Image(card.assetName)
                                                .resizable()
                                                .interpolation(.high)
                                                .scaledToFit()
                                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                                            Text(card.name)
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(Theme.cream)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.7)
                                        }
                                        .padding(6)
                                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panel.opacity(0.60)))
                                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.gold.opacity(0.18), lineWidth: 1))
                                    }
                                    .buttonStyle(PressScaleButtonStyle(scale: 0.95))
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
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
                VStack(spacing: 14) {
                    Image(card.assetName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(maxHeight: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                    VStack(spacing: 6) {
                        Text(card.name)
                            .font(.system(.title2, design: .rounded).weight(.bold))
                            .foregroundStyle(Theme.gold)
                        Text("\(card.category.name) category · \(card.categoryTitle)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 6) {
                            SectionTitle(text: "Text on the card")
                            Text(card.originalText)
                                .font(.subheadline)
                                .foregroundStyle(Theme.cream)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 6) {
                            SectionTitle(text: "How it works in Pocket Chess")
                            Text(card.rulesText)
                                .font(.subheadline)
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
                    .buttonStyle(GoldButtonStyle(prominent: false))
                }
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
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
    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    var body: some View {
        ZStack {
            WalnutBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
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
                            LazyVGrid(columns: columns, spacing: 10) {
                                ForEach(cards) { card in
                                    cardCell(card)
                                }
                            }
                        }
                    }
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
                            Label("Clear Saved Deck", systemImage: "trash")
                        }
                        .buttonStyle(GoldButtonStyle(prominent: false))
                    }
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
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
            HStack(spacing: 8) {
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
                                .frame(width: 50, height: 68)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(Theme.gold)
                                        .background(Circle().fill(Theme.ink))
                                        .offset(x: 4, y: -4)
                                }
                        }
                        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
        }
    }

    private var validationLine: some View {
        let count = selection.count
        let text: String
        if count < 6 {
            text = "Choose \(6 - count) more card\(6 - count == 1 ? "" : "s"). Tap a card to add it; tap it again to remove it."
        } else {
            text = "Deck is full (6 cards). Tap a selected card to remove it, or save your deck."
        }
        return Text(text)
            .font(.caption)
            .foregroundStyle(count == 6 ? Theme.success : Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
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
            VStack(spacing: 4) {
                Image(card.assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(card.name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(5)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? Theme.gold.opacity(0.26) : Theme.panel.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.14), lineWidth: selected ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if let index {
                    Text("\(index + 1)")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Theme.gold))
                        .padding(7)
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
