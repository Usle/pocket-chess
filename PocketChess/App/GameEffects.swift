import SwiftUI

/// Kinds of board effects emitted by `GameSession` after moves, captures and Power Cards.
/// The board overlay reads `session.effect` and draws rings, particles, flashes and labels.
enum BoardEffectKind: String, Equatable {
    case select
    case move
    case capture
    case castle
    case promotion
    case check
    case card
    case teleport
    case shield
    case wall
    case blast
    case hint
    case invalid
    case victory
    case defeat
    case draw

    /// Main tint for particles, rings and labels.
    var accent: Color {
        switch self {
        case .select: return Theme.select
        case .move: return Theme.cream
        case .capture: return Theme.danger
        case .castle: return Theme.cream
        case .promotion: return Theme.gold
        case .check: return Theme.danger
        case .card: return Theme.gold
        case .teleport: return Theme.target
        case .shield: return Theme.protect
        case .wall: return Theme.target
        case .blast: return Color(red: 1.0, green: 0.58, blue: 0.22)
        case .hint: return Theme.hint
        case .invalid: return Theme.danger
        case .victory: return Theme.gold
        case .defeat: return Theme.danger
        case .draw: return Theme.muted
        }
    }

    /// How long the effect runs before the session clears it.
    var duration: Double {
        switch self {
        case .select, .invalid: return 0.30
        case .move: return 0.38
        case .capture, .castle: return 0.55
        case .check, .promotion: return 0.75
        case .card, .shield, .wall: return 0.80
        case .teleport, .blast: return 0.85
        case .hint: return 1.10
        case .victory, .defeat, .draw: return 1.20
        }
    }

    /// Horizontal board shake in points while the effect plays. Zero means no shake.
    var shake: CGFloat {
        switch self {
        case .invalid: return 3
        case .castle, .teleport, .shield, .wall: return 2
        case .capture: return 4
        case .check, .promotion, .defeat: return 5
        case .victory: return 6
        case .blast: return 8
        default: return 0
        }
    }

    /// Number of sparks thrown from each effect square.
    var particleCount: Int {
        switch self {
        case .select, .invalid: return 4
        case .move: return 8
        case .castle: return 10
        case .draw, .defeat: return 10
        case .check: return 14
        case .card, .shield, .wall: return 16
        case .capture, .teleport: return 18
        case .promotion: return 22
        case .blast: return 28
        case .victory: return 36
        case .hint: return 0
        }
    }
}

/// One short-lived visual effect on the board.
struct BoardEffect: Identifiable, Equatable {
    let id: Int
    let kind: BoardEffectKind
    let squares: [Square]
    let actor: ChessColor
    let cardID: String?
    let title: String?

    var origin: Square? { squares.first }
    var target: Square? { squares.last }
}

extension BoardEffectKind {
    /// Maps a standard chess move to its effect.
    static func standard(_ record: MoveRecord) -> BoardEffectKind {
        if record.isCheckmate { return .victory }
        if record.isCheck { return .check }
        if record.move.promotion != nil { return .promotion }
        if record.move.isCastle { return .castle }
        if record.captured != nil { return .capture }
        return .move
    }

    /// Maps a Power Chess event to its effect.
    static func power(_ event: PowerEvent) -> BoardEffectKind {
        if let cardID = event.cardID { return cardKind(cardID) }
        if event.isCheckmate { return .victory }
        if event.isCheck { return .check }
        if event.notation.contains("x") || event.notation.contains("captured") { return .capture }
        return .move
    }

    /// Maps each of the 24 cards to the effect that fits its art and sound.
    static func cardKind(_ cardID: String) -> BoardEffectKind {
        switch cardID {
        case "rook_cannon":
            return .blast
        case "rook_castle_wall":
            return .wall
        case "king_royal_shield", "bishop_color_control", "knight_swap":
            return .shield
        case "queen_sniper", "bishop_long_shot", "bishop_diagonal_barrage", "queen_royal_dominance", "knight_fork":
            return .blast
        case "king_royal_retreat", "rook_teleport", "queen_queens_gambit", "queen_chaos_move",
             "bishop_portal", "knight_knight_jump", "knight_double_jump", "pawn_pawn_rush":
            return .teleport
        default:
            return .card
        }
    }
}
