import Foundation

// MARK: - Core chess value types

enum ChessColor: String, Codable, CaseIterable, Hashable {
    case white
    case black

    var opposite: ChessColor { self == .white ? .black : .white }
    var name: String { self == .white ? "White" : "Black" }
    var lowercaseName: String { self == .white ? "white" : "black" }
}

enum PieceKind: String, Codable, CaseIterable, Hashable {
    case king, queen, rook, bishop, knight, pawn

    /// Standard algebraic piece letter (empty for pawns).
    var letter: String {
        switch self {
        case .king: return "K"
        case .queen: return "Q"
        case .rook: return "R"
        case .bishop: return "B"
        case .knight: return "N"
        case .pawn: return ""
        }
    }

    var name: String { rawValue.capitalized }
    var pluralName: String { self == .bishop ? "bishops" : rawValue + "s" }

    /// Material value used for captured-piece ordering and evaluation.
    var value: Int {
        switch self {
        case .king: return 20000
        case .queen: return 900
        case .rook: return 500
        case .bishop: return 330
        case .knight: return 320
        case .pawn: return 100
        }
    }

    var isSliding: Bool { self == .queen || self == .rook || self == .bishop }
}

/// A chess piece. `id` gives every piece a stable identity across moves so that
/// SwiftUI animations and Power Chess protection effects can follow the piece.
struct Piece: Codable, Hashable {
    let color: ChessColor
    let kind: PieceKind
    let id: Int

    init(color: ChessColor, kind: PieceKind, id: Int = 0) {
        self.color = color
        self.kind = kind
        self.id = id
    }

    static func == (lhs: Piece, rhs: Piece) -> Bool {
        lhs.color == rhs.color && lhs.kind == rhs.kind && lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(color)
        hasher.combine(kind)
        hasher.combine(id)
    }

    var fenCharacter: String {
        let base: String
        switch kind {
        case .king: base = "k"
        case .queen: base = "q"
        case .rook: base = "r"
        case .bishop: base = "b"
        case .knight: base = "n"
        case .pawn: base = "p"
        }
        return color == .white ? base.uppercased() : base
    }
}

typealias Square = Int

extension Int {
    var file: Int { self & 7 }
    var rank: Int { self >> 3 }
    var isValidSquare: Bool { self >= 0 && self < 64 }

    /// Algebraic name, e.g. 0 -> "a1", 63 -> "h8".
    var squareName: String {
        guard isValidSquare else { return "??" }
        return "\(["a", "b", "c", "d", "e", "f", "g", "h"][file])\(rank + 1)"
    }
}

@inline(__always)
func sq(_ file: Int, _ rank: Int) -> Square {
    rank * 8 + file
}

/// A chess move. Flags are optional on the wire so the browser client can send
/// only `from`, `to` and `promotion`.
struct Move: Codable, Hashable {
    let from: Square
    let to: Square
    let promotion: PieceKind?
    let isEnPassant: Bool
    let isCastle: Bool
    let isDoublePawn: Bool

    init(from: Square, to: Square, promotion: PieceKind? = nil,
         isEnPassant: Bool = false, isCastle: Bool = false, isDoublePawn: Bool = false) {
        self.from = from
        self.to = to
        self.promotion = promotion
        self.isEnPassant = isEnPassant
        self.isCastle = isCastle
        self.isDoublePawn = isDoublePawn
    }

    private enum CodingKeys: String, CodingKey {
        case from, to, promotion, isEnPassant, isCastle, isDoublePawn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        from = try c.decode(Int.self, forKey: .from)
        to = try c.decode(Int.self, forKey: .to)
        promotion = try c.decodeIfPresent(PieceKind.self, forKey: .promotion)
        isEnPassant = try c.decodeIfPresent(Bool.self, forKey: .isEnPassant) ?? false
        isCastle = try c.decodeIfPresent(Bool.self, forKey: .isCastle) ?? false
        isDoublePawn = try c.decodeIfPresent(Bool.self, forKey: .isDoublePawn) ?? false
    }

    func matches(from: Square, to: Square, promotion: PieceKind?) -> Bool {
        self.from == from && self.to == to && self.promotion == promotion
    }
}

struct CastlingRights: Codable, Hashable {
    var whiteKingside = true
    var whiteQueenside = true
    var blackKingside = true
    var blackQueenside = true

    static let none = CastlingRights(whiteKingside: false, whiteQueenside: false,
                                     blackKingside: false, blackQueenside: false)

    var fen: String {
        var s = ""
        if whiteKingside { s += "K" }
        if whiteQueenside { s += "Q" }
        if blackKingside { s += "k" }
        if blackQueenside { s += "q" }
        return s.isEmpty ? "-" : s
    }

    mutating func clearKingside(_ color: ChessColor) {
        if color == .white { whiteKingside = false } else { blackKingside = false }
    }

    mutating func clearQueenside(_ color: ChessColor) {
        if color == .white { whiteQueenside = false } else { blackQueenside = false }
    }

    mutating func clearAll(_ color: ChessColor) {
        if color == .white {
            whiteKingside = false
            whiteQueenside = false
        } else {
            blackKingside = false
            blackQueenside = false
        }
    }
}

struct ChessPosition: Codable, Equatable {
    /// 64 squares, index 0 = a1, index 63 = h8.
    var board: [Piece?]
    var sideToMove: ChessColor
    var castling: CastlingRights
    /// En-passant target square (the square passed over), or nil.
    var enPassant: Square?
    var halfmoveClock: Int
    var fullmoveNumber: Int

    static let startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

    init(board: [Piece?], sideToMove: ChessColor = .white, castling: CastlingRights = .none,
         enPassant: Square? = nil, halfmoveClock: Int = 0, fullmoveNumber: Int = 1) {
        var padded = board
        if padded.count < 64 { padded.append(contentsOf: Array(repeating: nil, count: 64 - padded.count)) }
        if padded.count > 64 { padded = Array(padded.prefix(64)) }
        self.board = padded
        self.sideToMove = sideToMove
        self.castling = castling
        self.enPassant = enPassant
        self.halfmoveClock = halfmoveClock
        self.fullmoveNumber = fullmoveNumber
    }

    init(fen: String = ChessPosition.startFEN) {
        let parts = fen.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        var board = Array<Piece?>(repeating: nil, count: 64)
        var nextID = 1
        if let placement = parts.first {
            let ranks = placement.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            for (i, rankString) in ranks.enumerated() where i < 8 {
                let rank = 7 - i
                var file = 0
                for ch in rankString {
                    if let digit = ch.wholeNumberValue, (1...8).contains(digit) {
                        file += digit
                    } else {
                        let lower = ch.lowercased()
                        let color: ChessColor = ch.isUppercase ? .white : .black
                        let kind: PieceKind?
                        switch lower {
                        case "k": kind = .king
                        case "q": kind = .queen
                        case "r": kind = .rook
                        case "b": kind = .bishop
                        case "n": kind = .knight
                        case "p": kind = .pawn
                        default: kind = nil
                        }
                        if let kind, file < 8 {
                            board[sq(file, rank)] = Piece(color: color, kind: kind, id: nextID)
                            nextID += 1
                        }
                        file += 1
                    }
                }
            }
        }
        self.board = board
        self.sideToMove = (parts.count > 1 && parts[1] == "b") ? .black : .white
        var rights = CastlingRights.none
        if parts.count > 2 {
            let c = parts[2]
            rights.whiteKingside = c.contains("K")
            rights.whiteQueenside = c.contains("Q")
            rights.blackKingside = c.contains("k")
            rights.blackQueenside = c.contains("q")
        }
        self.castling = rights
        if parts.count > 3, parts[3] != "-", parts[3].count >= 2 {
            let fileChar = parts[3].first!
            let rankChar = parts[3].last!
            let files = ["a", "b", "c", "d", "e", "f", "g", "h"]
            if let f = files.firstIndex(of: String(fileChar)), let r = rankChar.wholeNumberValue {
                let s = sq(f, r - 1)
                self.enPassant = s.isValidSquare ? s : nil
            } else {
                self.enPassant = nil
            }
        } else {
            self.enPassant = nil
        }
        self.halfmoveClock = parts.count > 4 ? (Int(parts[4]) ?? 0) : 0
        self.fullmoveNumber = parts.count > 5 ? (Int(parts[5]) ?? 1) : 1
    }

    var fen: String {
        var rows: [String] = []
        for rank in stride(from: 7, through: 0, by: -1) {
            var row = ""
            var empty = 0
            for file in 0..<8 {
                if let piece = board[sq(file, rank)] {
                    if empty > 0 { row += String(empty); empty = 0 }
                    row += piece.fenCharacter
                } else {
                    empty += 1
                }
            }
            if empty > 0 { row += String(empty) }
            rows.append(row)
        }
        let ep = enPassant.map { $0.squareName } ?? "-"
        return "\(rows.joined(separator: "/")) \(sideToMove == .white ? "w" : "b") \(castling.fen) \(ep) \(halfmoveClock) \(fullmoveNumber)"
    }

    func piece(at square: Square) -> Piece? {
        guard square.isValidSquare else { return nil }
        return board[square]
    }

    func kingSquare(for color: ChessColor) -> Square? {
        for i in 0..<64 {
            if let p = board[i], p.kind == .king, p.color == color { return i }
        }
        return nil
    }
}

/// Extra board rules used only by Power Chess. The standard engine always uses
/// the empty default context.
struct RuleContext {
    var walls: Set<Square> = []
    /// Piece IDs that cannot be captured by the opponent.
    var protectedPieceIDs: [ChessColor: Set<Int>] = [:]

    static let standard = RuleContext()

    func isProtected(_ piece: Piece) -> Bool {
        protectedPieceIDs[piece.color]?.contains(piece.id) ?? false
    }

    func isWall(_ square: Square) -> Bool { walls.contains(square) }

    var isEmpty: Bool { walls.isEmpty && protectedPieceIDs.values.allSatisfy(\.isEmpty) }
}

enum GameStatusKind: String, Codable, CaseIterable {
    case ongoing
    case checkmate
    case stalemate
    case insufficientMaterial
    case threefoldRepetition
    case fiftyMoveRule
    case drawAgreed
    case resigned
    case timeout
}

struct GameStatus: Codable, Equatable {
    var kind: GameStatusKind
    var winner: ChessColor?
    var reason: String

    static let ongoing = GameStatus(kind: .ongoing, winner: nil, reason: "")

    var isOver: Bool { kind != .ongoing }
    var isDraw: Bool {
        winner == nil && kind != .ongoing
    }

    var title: String {
        switch kind {
        case .ongoing: return "Game in progress"
        case .checkmate: return "Checkmate"
        case .stalemate: return "Stalemate"
        case .insufficientMaterial, .threefoldRepetition, .fiftyMoveRule, .drawAgreed:
            return "Draw"
        case .resigned: return "\(winner?.name ?? "Winner") wins"
        case .timeout: return "\(winner?.name ?? "Winner") wins"
        }
    }

    func headline(for player: ChessColor?) -> String {
        guard kind != .ongoing else { return "Game in progress" }
        if let player {
            if winner == player { return "You win!" }
            if winner == player.opposite { return "You lose" }
            return "Draw"
        }
        if let winner { return "\(winner.name) wins" }
        return "Draw"
    }

    var detail: String {
        switch kind {
        case .ongoing: return ""
        case .checkmate: return "\(winner?.name ?? "Winner") wins by checkmate."
        case .stalemate: return "No legal moves. The game is a draw."
        case .insufficientMaterial: return "Neither side has enough material to mate."
        case .threefoldRepetition: return "The same position occurred three times."
        case .fiftyMoveRule: return "Fifty moves passed without a pawn move or capture."
        case .drawAgreed: return "Both players agreed to a draw."
        case .resigned: return "\(winner?.opposite.name ?? "The opponent") resigned."
        case .timeout: return "\(winner?.opposite.name ?? "The opponent") ran out of time."
        }
    }
}

enum AIDifficulty: Int, Codable, CaseIterable, Identifiable {
    case beginner = 1
    case casual = 2
    case intermediate = 3
    case advanced = 4
    case expert = 5

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .beginner: return "Beginner"
        case .casual: return "Casual"
        case .intermediate: return "Intermediate"
        case .advanced: return "Advanced"
        case .expert: return "Expert"
        }
    }

    var stars: Int { rawValue }

    var summary: String {
        switch self {
        case .beginner: return "Learns the basics. Makes simple mistakes and can overlook tactics."
        case .casual: return "Knows basic tactics and piece development."
        case .intermediate: return "Uses positional evaluation and sees short tactics."
        case .advanced: return "Strong tactical and positional play with a deeper search."
        case .expert: return "Deep iterative search with quiescence. Its strongest play."
        }
    }
}
