import Foundation

struct PowerCard: Identifiable, Hashable {
    let id: String
    let name: String
    let category: PieceKind
    let originalText: String
    let rulesText: String

    var assetName: String { "card_\(id)" }
    var categoryTitle: String { category.rawValue.uppercased() }
}

/// The 24 cards, in the same order as the supplied 6 x 4 reference sheet.
enum PowerCardCatalog {
    static let all: [PowerCard] = [
        PowerCard(id: "king_royal_shield", name: "Royal Shield", category: .king,
                  originalText: "Your king cannot be captured this turn.",
                  rulesText: "For the opponent's next turn, special capture effects cannot target your king. Normal check, checkmate and king-safety rules still apply. The king is never capturable."),
        PowerCard(id: "king_royal_retreat", name: "Royal Retreat", category: .king,
                  originalText: "Move your king to any empty square.",
                  rulesText: "Teleport your king to any empty square where it is not in check. It may not land on a piece, cross a wall, or castling-rights-related squares do not apply. This is not castling."),
        PowerCard(id: "king_emergency_call", name: "Emergency Call", category: .king,
                  originalText: "Bring a captured piece back to the board.",
                  rulesText: "Choose one of your captured non-king pieces and place it on an empty square on your own half of the board. The position must leave your king safe."),
        PowerCard(id: "king_last_stand", name: "Last Stand", category: .king,
                  originalText: "If your king is in check, block it with any piece.",
                  rulesText: "When a rook, bishop or queen checks your king, relocate one friendly non-king piece to an empty square between the attacker and the king. The final position must leave your king safe."),
        PowerCard(id: "rook_rooks_sprint", name: "Rook's Sprint", category: .rook,
                  originalText: "Move the rook again this turn.",
                  rulesText: "Choose a rook and make two legal rook moves with it this turn. Each move must obey rook movement, walls, protected pieces and king safety."),
        PowerCard(id: "rook_castle_wall", name: "Castle Wall", category: .rook,
                  originalText: "Place a temporary wall on any empty squares in a straight line.",
                  rulesText: "Place a stone wall on one to three consecutive empty squares in a straight line. Walls block movement, lines and attacks, cannot be occupied, and vanish after the opponent completes their next turn."),
        PowerCard(id: "rook_cannon", name: "Rook Cannon", category: .rook,
                  originalText: "Capture a piece anywhere on the same rank or file.",
                  rulesText: "Pick a rook, then capture an enemy non-king piece on its rank or file. It ignores intervening pieces, but not walls, protection or king safety."),
        PowerCard(id: "rook_teleport", name: "Rook Teleport", category: .rook,
                  originalText: "Move the rook to any empty square.",
                  rulesText: "Teleport one of your rooks to any empty, wall-free square that leaves your king safe."),
        PowerCard(id: "queen_sniper", name: "Sniper", category: .queen,
                  originalText: "Fly over and capture any piece on the board.",
                  rulesText: "With a queen on the board, remove any enemy non-king piece anywhere, regardless of blockers or walls. Your king must be safe afterwards. The queen stays where she is."),
        PowerCard(id: "queen_queens_gambit", name: "Queen's Gambit", category: .queen,
                  originalText: "Move the queen like a knight (b L-shape).",
                  rulesText: "Move one of your queens in a knight's L-shape, jumping over pieces. It may land on an empty square or capture an enemy non-king piece. Your king must stay safe."),
        PowerCard(id: "queen_royal_dominance", name: "Royal Dominance", category: .queen,
                  originalText: "Capture up to 2 pieces with one move.",
                  rulesText: "Your queen advances along one queen line and captures up to two enemy non-king pieces on that ray. It stops on the last captured piece. It cannot pass a wall, a friendly piece, a protected piece, or a third enemy."),
        PowerCard(id: "queen_chaos_move", name: "Chaos Move", category: .queen,
                  originalText: "Move the queen to any square, ignoring pieces.",
                  rulesText: "Teleport a queen to any square, ignoring pieces. It cannot land on a friendly piece or wall. It may capture one enemy non-king piece. Your king must stay safe."),
        PowerCard(id: "bishop_long_shot", name: "Long Shot", category: .bishop,
                  originalText: "Capture a piece on the longest diagonal.",
                  rulesText: "With a bishop on the board, capture any enemy non-king piece on either of the two longest diagonals (a1-h8 or a8-h1), regardless of blockers. The bishop stays in place."),
        PowerCard(id: "bishop_portal", name: "Bishop Portal", category: .bishop,
                  originalText: "Teleport to any square of your color.",
                  rulesText: "Teleport one of your bishops to any empty, wall-free square of the same square colour as its current square, if your king stays safe."),
        PowerCard(id: "bishop_diagonal_barrage", name: "Diagonal Barrage", category: .bishop,
                  originalText: "Capture up to 2 pieces on different diagonals.",
                  rulesText: "Capture up to two enemy non-king pieces, each the first piece on a different diagonal ray from one of your bishops. The bishop stays in place. Walls and pieces block rays."),
        PowerCard(id: "bishop_color_control", name: "Color Control", category: .bishop,
                  originalText: "All your pieces on this color are safe this turn.",
                  rulesText: "Choose one of your bishops. Every friendly piece standing on the same square colour as that bishop becomes immune to enemy captures until the opponent completes their next turn."),
        PowerCard(id: "knight_knight_jump", name: "Knight Jump", category: .knight,
                  originalText: "Move to any square within 3 spaces.",
                  rulesText: "Teleport one of your knights to any square within three squares measured as a king's distance (Chebyshev distance 1 to 3). It may capture an enemy non-king piece. Your king must stay safe."),
        PowerCard(id: "knight_double_jump", name: "Double Jump", category: .knight,
                  originalText: "Move the knight twice.",
                  rulesText: "Choose a knight and make two consecutive legal knight moves with the same knight. Captures are allowed on either move. Each move must leave your king safe."),
        PowerCard(id: "knight_fork", name: "Fork", category: .knight,
                  originalText: "Capture 2 pieces with one move.",
                  rulesText: "Make a legal knight capture. Then also capture one other enemy non-king piece attacked by the knight from its new square. The final position must leave your king safe."),
        PowerCard(id: "knight_swap", name: "Knight Swap", category: .knight,
                  originalText: "Swap places with any piece.",
                  rulesText: "Swap one of your knights with any non-king piece, friendly or enemy. Both kings must be safe after the atomic swap."),
        PowerCard(id: "pawn_en_passant", name: "En Passant", category: .pawn,
                  originalText: "Capture a pawn that just moved two squares.",
                  rulesText: "Perform a legal en passant capture against an enemy pawn that just moved two squares. If no legal en passant capture exists, this card cannot be activated."),
        PowerCard(id: "pawn_promotion_boost", name: "Promotion Boost", category: .pawn,
                  originalText: "Promote to any piece (queen, rook, bishop or knight).",
                  rulesText: "Promote one of your pawns in place, anywhere on the board, into a queen, rook, bishop or knight. The new piece keeps the pawn's piece identity."),
        PowerCard(id: "pawn_pawn_rush", name: "Pawn Rush", category: .pawn,
                  originalText: "Move two squares forward.",
                  rulesText: "Advance one of your pawns two squares forward, even if it has moved before. Both squares must be empty and wall-free. It cannot enter the last rank. If it starts from its home rank, the opponent may capture it en passant."),
        PowerCard(id: "pawn_sacrifice", name: "Sacrifice", category: .pawn,
                  originalText: "Offer this pawn to remove an enemy piece.",
                  rulesText: "Remove one of your pawns and one enemy non-king piece anywhere on the board. Your king must be safe afterwards. Both pieces count as captured."),
    ]

    static let byID: [String: PowerCard] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func card(_ id: String) -> PowerCard? { byID[id] }
}

struct PowerCardState: Codable, Hashable, Identifiable {
    let cardID: String
    var used: Bool
    var id: String { cardID }
}

struct PlayerHands: Codable, Hashable {
    var white: [PowerCardState]
    var black: [PowerCardState]

    subscript(color: ChessColor) -> [PowerCardState] {
        get { color == .white ? white : black }
        set { if color == .white { white = newValue } else { black = newValue } }
    }

    func state(of cardID: String, for color: ChessColor) -> PowerCardState? {
        self[color].first { $0.cardID == cardID }
    }
}

enum DeckError: LocalizedError, Equatable {
    case wrongCount(Int)
    case duplicateCard(String)
    case unknownCard(String)

    var errorDescription: String? {
        switch self {
        case .wrongCount(let n): return "A deck must have exactly 6 cards (you selected \(n))."
        case .duplicateCard(let id): return "This card is already in the deck: \(PowerCardCatalog.card(id)?.name ?? id)."
        case .unknownCard(let id): return "Unknown card: \(id)."
        }
    }
}

enum PowerDeckBuilder {
    static let deckSize = 6

    /// Validates a custom deck: exactly six different known cards.
    static func validate(_ ids: [String]) throws {
        guard ids.count == deckSize else { throw DeckError.wrongCount(ids.count) }
        var seen: Set<String> = []
        for id in ids {
            guard PowerCardCatalog.byID[id] != nil else { throw DeckError.unknownCard(id) }
            if seen.contains(id) { throw DeckError.duplicateCard(id) }
            seen.insert(id)
        }
    }

    static func isValid(_ ids: [String]) -> Bool {
        (try? validate(ids)) != nil
    }

    /// Quick Play deck: one random card from each of the six piece categories.
    /// Both players therefore always get the same spread of categories.
    static func quickDeck(excluding: Set<String> = [], seed: UInt64? = nil) -> [String] {
        var rng = SplitMix64(seed: seed ?? UInt64.random(in: 0...UInt64.max))
        var deck: [String] = []
        for category in [PieceKind.king, .rook, .queen, .bishop, .knight, .pawn] {
            let pool = PowerCardCatalog.all.filter { $0.category == category && !excluding.contains($0.id) }
            let fallback = PowerCardCatalog.all.filter { $0.category == category }
            let choices = pool.isEmpty ? fallback : pool
            if !choices.isEmpty {
                deck.append(choices[Int.random(in: 0..<choices.count, using: &rng)].id)
            }
        }
        return deck
    }

    /// Ensures both Quick Play hands are valid.
    static func quickHands(seed: UInt64? = nil) -> (white: [String], black: [String]) {
        let white = quickDeck(seed: seed)
        let black = quickDeck(excluding: Set(white), seed: seed.map { $0 &+ 101 })
        return (white, black)
    }

    static func cards(for ids: [String]) -> [PowerCard] {
        ids.compactMap { PowerCardCatalog.card($0) }
    }
}
