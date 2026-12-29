import SwiftUI

// MARK: - Category tabs

private func pieceKindCode(_ kind: PieceKind) -> String {
    switch kind {
    case .king: return "wK"
    case .queen: return "wQ"
    case .rook: return "wR"
    case .bishop: return "wB"
    case .knight: return "wN"
    case .pawn: return "wP"
    }
}

/// Six piece-category chips in a 3 x 2 grid. Every chip stays visible on small screens.
struct CardCategoryTabs: View {
    @Binding var selection: Int
    @EnvironmentObject var settings: AppSettings
    private let categories = PieceKind.allCases

    var body: some View {
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: 5),
            GridItem(.flexible(), spacing: 5),
            GridItem(.flexible(), spacing: 5)
        ], spacing: 5) {
            ForEach(Array(categories.enumerated()), id: \.offset) { index, category in
                let active = selection == index
                Button {
                    guard selection != index else { return }
                    Haptics.selection()
                    selection = index
                } label: {
                    HStack(spacing: 4) {
                        Image(settings.pieceTheme.assetPrefix + pieceKindCode(category))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 14, height: 14)
                        Text(category.name)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(active ? Theme.ink : Theme.cream)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 28)
                    .background(
                        Capsule().fill(active
                                       ? AnyShapeStyle(Theme.goldGradient)
                                       : AnyShapeStyle(Theme.panelLight.opacity(0.85)))
                    )
                    .overlay(Capsule().stroke(active ? Color.clear : Theme.gold.opacity(0.26), lineWidth: 1))
                }
                .buttonStyle(PressScaleButtonStyle(scale: 0.95))
            }
        }
    }
}

// MARK: - Card collection

struct CardCollectionView: View {
    @EnvironmentObject var session: GameSession
    @State private var categoryIndex = 0
    @State private var detail: PowerCard?
    @State private var previewOpened = false
    private let categories = PieceKind.allCases

    var body: some View {
        let category = categories[categoryIndex]
        let cards = PowerCardCatalog.all.filter { $0.category == category }
        CenteredScreen(maxWidth: 460, spacing: 8) {
            ScreenHeader(title: "Card Collection", subtitle: "Tap a card to inspect it and read its rules", trailing: "24") {
                session.backToMenu()
            }
            CardCategoryTabs(selection: $categoryIndex)
            HStack(spacing: 6) {
                ForEach(cards) { card in
                    Button {
                        Haptics.selection()
                        detail = card
                    } label: {
                        cardTile(card)
                    }
                    .buttonStyle(PressScaleButtonStyle(scale: 0.96))
                }
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(category.name.uppercased()) CARDS · 4 OF 24")
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(Theme.gold)
                    Text("Every card can be used once per game. Tap a card to look at it up close and read the exact rule used in the app.")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheet(item: $detail) { card in
            CardDetailSheet(card: card)
        }
        .onAppear {
            #if DEBUG
            // Preview/screenshot hook: open the card inspector for one card.
            if !previewOpened, let card = session.previewInspectedCard {
                previewOpened = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    detail = card
                }
            }
            #endif
        }
    }

    private func cardTile(_ card: PowerCard) -> some View {
        VStack(spacing: 3) {
            Image(card.assetName)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .frame(height: 116)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            Text(card.name)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Text(card.categoryTitle)
                .font(.system(size: 7, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Theme.gold)
        }
        .padding(5)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.panel.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.gold.opacity(0.22), lineWidth: 1))
    }
}

// MARK: - Deck builder

struct DeckBuilderView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var categoryIndex = 0
    @State private var selection: [String] = []
    @State private var loaded = false
    @State private var inspected: PowerCard?
    private let categories = PieceKind.allCases

    var body: some View {
        let category = categories[categoryIndex]
        let cards = PowerCardCatalog.all.filter { $0.category == category }
        CenteredScreen(maxWidth: 460, spacing: 8) {
            ScreenHeader(title: "Deck Builder", subtitle: "Pick exactly 6 different cards", trailing: "\(selection.count)/6") {
                session.backToMenu()
            }
            selectedStrip
            validationLine
            CardCategoryTabs(selection: $categoryIndex)
            HStack(spacing: 6) {
                ForEach(cards) { card in
                    cardSlot(card)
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
                if !settings.customDeck.isEmpty || !selection.isEmpty {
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
        .sheet(item: $inspected) { card in
            CardDetailSheet(card: card)
        }
        .onAppear {
            if !loaded {
                selection = settings.customDeck
                loaded = true
            }
        }
    }

    private var selectedStrip: some View {
        HStack(spacing: 5) {
            ForEach(0..<6, id: \.self) { index in
                if index < selection.count, let card = PowerCardCatalog.card(selection[index]) {
                    Button {
                        selection.remove(at: index)
                        Haptics.selection()
                    } label: {
                        Image(card.assetName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 38, height: 38)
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
                    .frame(maxWidth: .infinity)
                } else {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Theme.gold.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .overlay(
                            Text("\(index + 1)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Theme.muted.opacity(0.7))
                        )
                }
            }
        }
        .frame(height: 42)
    }

    private var validationLine: some View {
        let count = selection.count
        let text: String
        if count < 6 {
            text = "Choose \(6 - count) more card\(6 - count == 1 ? "" : "s"). Tap a card to add it, or \u{24D8} to inspect it."
        } else {
            text = "Deck is full. Tap a card to remove it, or save your deck."
        }
        return Text(text)
            .font(.system(size: 9.5))
            .foregroundStyle(count == 6 ? Theme.success : Theme.muted)
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func cardSlot(_ card: PowerCard) -> some View {
        let index = selection.firstIndex(of: card.id)
        let selected = index != nil
        return ZStack(alignment: .topLeading) {
            Button {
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
                VStack(spacing: 3) {
                    Image(card.assetName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 116)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                    Text(card.name)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                }
                .padding(5)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(selected ? Theme.gold.opacity(0.20) : Theme.panel.opacity(0.72))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(selected ? Theme.gold : Theme.gold.opacity(0.20), lineWidth: selected ? 1.8 : 1)
                )
                .overlay(alignment: .topTrailing) {
                    if let index {
                        Text("\(index + 1)")
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 16, height: 16)
                            .background(Circle().fill(Theme.gold))
                            .padding(7)
                    }
                }
            }
            .buttonStyle(PressScaleButtonStyle(scale: 0.96))
            .animation(.easeOut(duration: 0.14), value: selected)
            Button {
                Haptics.selection()
                inspected = card
            } label: {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.goldBright)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Theme.bgBottom.opacity(0.86)))
                    .overlay(Circle().stroke(Theme.gold.opacity(0.5), lineWidth: 1))
            }
            .buttonStyle(PressScaleButtonStyle(scale: 0.9))
            .accessibilityLabel("Inspect \(card.name)")
            .padding(3)
        }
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
