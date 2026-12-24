import Foundation

struct SlidingChecker: Equatable {
    let from: Square
    /// Empty squares strictly between the checker and the king, from king to checker.
    let between: [Square]
}

/// Pure standard chess move generation and attack detection. Power Chess passes a
/// `RuleContext` for walls and protected pieces; Standard Chess always uses `.standard`.
enum ChessRules {
    static let knightOffsets: [(Int, Int)] = [
        (-2, -1), (-2, 1), (-1, -2), (-1, 2),
        (1, -2), (1, 2), (2, -1), (2, 1)
    ]
    static let diagonalDirections: [(Int, Int)] = [(-1, -1), (-1, 1), (1, -1), (1, 1)]
    static let orthogonalDirections: [(Int, Int)] = [(-1, 0), (1, 0), (0, -1), (0, 1)]
    static let allDirections: [(Int, Int)] = diagonalDirections + orthogonalDirections

    // MARK: - Move generation

    static func pseudoLegalMoves(in position: ChessPosition, for color: ChessColor? = nil,
                                 context: RuleContext = .standard) -> [Move] {
        let movingColor = color ?? position.sideToMove
        var moves: [Move] = []
        let board = position.board
        let walls = context.walls

        func canLandOn(_ target: Square, allowCapture: Bool) -> Piece? {
            guard !walls.contains(target), let targetPiece = board[target] else { return nil }
            guard targetPiece.color != movingColor, allowCapture else { return nil }
            guard targetPiece.kind != .king, !context.isProtected(targetPiece) else { return nil }
            return targetPiece
        }

        for from in 0..<64 {
            guard let piece = board[from], piece.color == movingColor else { continue }
            let file = from.file
            let rank = from.rank

            switch piece.kind {
            case .pawn:
                let dir = movingColor == .white ? 1 : -1
                let startRank = movingColor == .white ? 1 : 6
                let promoRank = movingColor == .white ? 7 : 0
                let oneRank = rank + dir
                if oneRank >= 0 && oneRank < 8 {
                    let one = sq(file, oneRank)
                    if board[one] == nil && !walls.contains(one) {
                        appendPawnMove(from: from, to: one, promotionRank: promoRank, into: &moves)
                        if rank == startRank {
                            let twoRank = rank + dir * 2
                            if twoRank >= 0 && twoRank < 8 {
                                let two = sq(file, twoRank)
                                if board[two] == nil && !walls.contains(two) {
                                    moves.append(Move(from: from, to: two, isDoublePawn: true))
                                }
                            }
                        }
                    }
                    for df in [-1, 1] {
                        let tf = file + df
                        guard tf >= 0 && tf < 8 else { continue }
                        let target = sq(tf, oneRank)
                        if walls.contains(target) { continue }
                        if let targetPiece = board[target], targetPiece.color != movingColor {
                            if targetPiece.kind != .king, !context.isProtected(targetPiece) {
                                appendPawnMove(from: from, to: target, promotionRank: promoRank, into: &moves)
                            }
                        } else if let ep = position.enPassant, ep == target, board[target] == nil {
                            let capturedSquare = sq(tf, rank)
                            if let captured = board[capturedSquare], captured.color != movingColor,
                               captured.kind == .pawn, !context.isProtected(captured) {
                                moves.append(Move(from: from, to: target, isEnPassant: true))
                            }
                        }
                    }
                }

            case .knight:
                for (dx, dy) in Self.knightOffsets {
                    let tf = file + dx
                    let tr = rank + dy
                    guard tf >= 0 && tf < 8 && tr >= 0 && tr < 8 else { continue }
                    let target = sq(tf, tr)
                    if let targetPiece = board[target] {
                        if targetPiece.color == movingColor { continue }
                        if targetPiece.kind == .king || context.isProtected(targetPiece) { continue }
                        if walls.contains(target) { continue }
                        moves.append(Move(from: from, to: target))
                    } else if !walls.contains(target) {
                        moves.append(Move(from: from, to: target))
                    }
                }

            case .bishop, .rook, .queen:
                let directions: [(Int, Int)]
                switch piece.kind {
                case .bishop: directions = Self.diagonalDirections
                case .rook: directions = Self.orthogonalDirections
                default: directions = Self.allDirections
                }
                for (dx, dy) in directions {
                    var tf = file + dx
                    var tr = rank + dy
                    while tf >= 0 && tf < 8 && tr >= 0 && tr < 8 {
                        let target = sq(tf, tr)
                        if walls.contains(target) { break }
                        if let targetPiece = board[target] {
                            if targetPiece.color != movingColor, targetPiece.kind != .king,
                               !context.isProtected(targetPiece) {
                                moves.append(Move(from: from, to: target))
                            }
                            break
                        }
                        moves.append(Move(from: from, to: target))
                        tf += dx
                        tr += dy
                    }
                }

            case .king:
                for (dx, dy) in Self.allDirections {
                    let tf = file + dx
                    let tr = rank + dy
                    guard tf >= 0 && tf < 8 && tr >= 0 && tr < 8 else { continue }
                    let target = sq(tf, tr)
                    if walls.contains(target) { continue }
                    if let targetPiece = board[target] {
                        if targetPiece.color == movingColor { continue }
                        if targetPiece.kind == .king || context.isProtected(targetPiece) { continue }
                    }
                    moves.append(Move(from: from, to: target))
                }
                appendCastlingMoves(in: position, color: movingColor, context: context, into: &moves)
            }
        }
        return moves
    }

    private static func appendPawnMove(from: Square, to: Square, promotionRank: Int, into moves: inout [Move]) {
        if to.rank == promotionRank {
            for kind in [PieceKind.queen, .rook, .bishop, .knight] {
                moves.append(Move(from: from, to: to, promotion: kind))
            }
        } else {
            moves.append(Move(from: from, to: to))
        }
    }

    private static func appendCastlingMoves(in position: ChessPosition, color: ChessColor,
                                            context: RuleContext, into moves: inout [Move]) {
        let homeRank = color == .white ? 0 : 7
        let kingFrom = sq(4, homeRank)
        let enemy = color.opposite
        guard let king = position.board[kingFrom], king.kind == .king, king.color == color else { return }
        guard !isSquareAttacked(kingFrom, by: enemy, in: position, context: context) else { return }

        let kingsideRight = color == .white ? position.castling.whiteKingside : position.castling.blackKingside
        if kingsideRight {
            let f = sq(5, homeRank), g = sq(6, homeRank), rookSq = sq(7, homeRank)
            if position.board[f] == nil, position.board[g] == nil,
               !context.walls.contains(f), !context.walls.contains(g),
               let rook = position.board[rookSq], rook.kind == .rook, rook.color == color,
               !isSquareAttacked(f, by: enemy, in: position, context: context),
               !isSquareAttacked(g, by: enemy, in: position, context: context) {
                moves.append(Move(from: kingFrom, to: g, isCastle: true))
            }
        }

        let queensideRight = color == .white ? position.castling.whiteQueenside : position.castling.blackQueenside
        if queensideRight {
            let b = sq(1, homeRank), c = sq(2, homeRank), d = sq(3, homeRank), rookSq = sq(0, homeRank)
            if position.board[b] == nil, position.board[c] == nil, position.board[d] == nil,
               !context.walls.contains(b), !context.walls.contains(c), !context.walls.contains(d),
               let rook = position.board[rookSq], rook.kind == .rook, rook.color == color,
               !isSquareAttacked(d, by: enemy, in: position, context: context),
               !isSquareAttacked(c, by: enemy, in: position, context: context) {
                moves.append(Move(from: kingFrom, to: c, isCastle: true))
            }
        }
    }

    static func legalMoves(in position: ChessPosition, for color: ChessColor? = nil,
                           context: RuleContext = .standard) -> [Move] {
        let movingColor = color ?? position.sideToMove
        let pseudo = pseudoLegalMoves(in: position, for: movingColor, context: context)
        var legal: [Move] = []
        legal.reserveCapacity(pseudo.count)
        for move in pseudo {
            var next = position
            _ = next.applyUnchecked(move, advanceTurn: false)
            guard let king = next.kingSquare(for: movingColor) else { continue }
            if !isSquareAttacked(king, by: movingColor.opposite, in: next, context: context) {
                legal.append(move)
            }
        }
        return legal
    }

    static func legalMoves(from square: Square, in position: ChessPosition,
                           context: RuleContext = .standard) -> [Move] {
        let color = position.sideToMove
        return legalMoves(in: position, for: color, context: context).filter { $0.from == square }
    }

    // MARK: - Attacks and check

    static func isSquareAttacked(_ target: Square, by attacker: ChessColor,
                                 in position: ChessPosition, context: RuleContext = .standard) -> Bool {
        let board = position.board
        let tf = target.file
        let tr = target.rank
        let walls = context.walls

        // Pawns
        let pawnRank = tr + (attacker == .white ? -1 : 1)
        if pawnRank >= 0 && pawnRank < 8 {
            for df in [-1, 1] {
                let f = tf + df
                if f >= 0 && f < 8 {
                    if let p = board[sq(f, pawnRank)], p.color == attacker, p.kind == .pawn { return true }
                }
            }
        }

        // Knights
        for (dx, dy) in Self.knightOffsets {
            let f = tf + dx, r = tr + dy
            if f >= 0 && f < 8 && r >= 0 && r < 8 {
                if let p = board[sq(f, r)], p.color == attacker, p.kind == .knight { return true }
            }
        }

        // King
        for (dx, dy) in Self.allDirections {
            let f = tf + dx, r = tr + dy
            if f >= 0 && f < 8 && r >= 0 && r < 8 {
                if let p = board[sq(f, r)], p.color == attacker, p.kind == .king { return true }
            }
        }

        // Sliding pieces. A wall on a square stops the ray and blocks the attack.
        for (dx, dy) in Self.diagonalDirections {
            var f = tf + dx, r = tr + dy
            while f >= 0 && f < 8 && r >= 0 && r < 8 {
                let s = sq(f, r)
                if walls.contains(s) { break }
                if let p = board[s] {
                    if p.color == attacker && (p.kind == .bishop || p.kind == .queen) { return true }
                    break
                }
                f += dx; r += dy
            }
        }
        for (dx, dy) in Self.orthogonalDirections {
            var f = tf + dx, r = tr + dy
            while f >= 0 && f < 8 && r >= 0 && r < 8 {
                let s = sq(f, r)
                if walls.contains(s) { break }
                if let p = board[s] {
                    if p.color == attacker && (p.kind == .rook || p.kind == .queen) { return true }
                    break
                }
                f += dx; r += dy
            }
        }
        return false
    }

    static func isInCheck(_ color: ChessColor, in position: ChessPosition,
                          context: RuleContext = .standard) -> Bool {
        guard let king = position.kingSquare(for: color) else { return false }
        return isSquareAttacked(king, by: color.opposite, in: position, context: context)
    }

    /// Sliding enemy pieces currently giving check, including the empty squares
    /// between the checker and the king (the squares Last Stand can block).
    static func slidingCheckers(of kingSquare: Square, by attacker: ChessColor,
                                in position: ChessPosition,
                                context: RuleContext = .standard) -> [SlidingChecker] {
        var result: [SlidingChecker] = []
        let kf = kingSquare.file, kr = kingSquare.rank
        let rays: [(Int, Int, Set<PieceKind>)] =
            Self.diagonalDirections.map { ($0.0, $0.1, [.bishop, .queen]) } +
            Self.orthogonalDirections.map { ($0.0, $0.1, [.rook, .queen]) }
        for (dx, dy, kinds) in rays {
            var f = kf + dx, r = kr + dy
            var between: [Square] = []
            while f >= 0 && f < 8 && r >= 0 && r < 8 {
                let s = sq(f, r)
                if context.walls.contains(s) { break }
                if let p = position.board[s] {
                    if p.color == attacker && kinds.contains(p.kind) {
                        result.append(SlidingChecker(from: s, between: between))
                    }
                    break
                }
                between.append(s)
                f += dx; r += dy
            }
        }
        return result
    }

    // MARK: - Draw helpers

    static func isInsufficientMaterial(in position: ChessPosition) -> Bool {
        var minorCount = 0
        var bishopColors: Set<Int> = []
        for p in position.board.compactMap({ $0 }) {
            switch p.kind {
            case .king: continue
            case .pawn, .rook, .queen: return false
            case .bishop:
                minorCount += 1
                bishopColors.insert((p.color == .white ? 0 : 1) ^ (p.id & 1) ^ 1)
                // Bishop square colour is stored separately below for correctness.
            case .knight:
                minorCount += 1
            }
        }
        // Recompute bishop square colours precisely from board indexes.
        bishopColors.removeAll()
        for i in 0..<64 {
            if let p = position.board[i], p.kind == .bishop {
                bishopColors.insert((i.file + i.rank) % 2)
            }
        }
        if minorCount == 0 { return true }
        if minorCount == 1 { return true }
        let onlyBishops = position.board.compactMap { $0 }.allSatisfy { $0.kind == .king || $0.kind == .bishop }
        return onlyBishops && bishopColors.count <= 1
    }

    /// Position identity for threefold repetition (placement, side, castling, ep).
    static func positionKey(for position: ChessPosition) -> String {
        let parts = position.fen.split(separator: " ")
        return parts.prefix(4).joined(separator: " ")
    }

    // MARK: - SAN

    static func san(move: Move, in prePosition: ChessPosition, captured: Piece?,
                    isCheck: Bool, isCheckmate: Bool) -> String {
        guard let piece = prePosition.board[move.from] else { return "?" }
        if move.isCastle {
            return (move.to.file == 6 ? "O-O" : "O-O-O") + (isCheckmate ? "#" : isCheck ? "+" : "")
        }
        var text = ""
        if piece.kind == .pawn {
            if captured != nil {
                text += "\(["a", "b", "c", "d", "e", "f", "g", "h"][move.from.file])x"
            }
            text += move.to.squareName
            if let promotion = move.promotion {
                text += "=\(promotion.letter)"
            }
        } else {
            text += piece.kind.letter
            let others = legalMoves(in: prePosition, for: piece.color).filter {
                $0.to == move.to && $0.from != move.from && prePosition.board[$0.from]?.kind == piece.kind
            }
            if !others.isEmpty {
                let sameFile = others.contains { $0.from.file == move.from.file }
                let sameRank = others.contains { $0.from.rank == move.from.rank }
                if !sameFile {
                    text += ["a", "b", "c", "d", "e", "f", "g", "h"][move.from.file]
                } else if !sameRank {
                    text += "\(move.from.rank + 1)"
                } else {
                    text += move.from.squareName
                }
            }
            if captured != nil { text += "x" }
            text += move.to.squareName
        }
        if isCheckmate { text += "#" } else if isCheck { text += "+" }
        return text
    }
}

// MARK: - Applying moves

extension ChessPosition {
    /// Applies a pseudo-legal move without checking king safety.
    /// - Parameters:
    ///   - advanceTurn: when false (Power Chess multi-step turns), the side to move
    ///     and fullmove counter stay unchanged.
    /// - Returns: the captured piece, if any (including an en-passant pawn).
    @discardableResult
    mutating func applyUnchecked(_ move: Move, advanceTurn: Bool = true) -> Piece? {
        guard let moving = board[move.from] else { return nil }
        let dir = moving.color == .white ? 1 : -1
        let promotionRank = moving.color == .white ? 7 : 0
        var captured: Piece?

        // Remove captured piece first so castling rights see the capture square.
        if move.isEnPassant {
            let capturedSquare = move.to + (dir == 1 ? -8 : 8)
            captured = board[capturedSquare]
            board[capturedSquare] = nil
        } else if let target = board[move.to], target.color != moving.color {
            captured = target
        }

        // Update castling rights for king/rook moves and rook captures.
        if moving.kind == .king {
            castling.clearAll(moving.color)
        }
        if moving.kind == .rook {
            clearRookRight(at: move.from, color: moving.color)
        }
        if let captured, captured.kind == .rook {
            clearRookRight(at: move.to, color: captured.color)
        }

        board[move.from] = nil

        // Castling also moves the rook.
        if move.isCastle {
            let homeRank = moving.color == .white ? 0 : 7
            let kingside = move.to.file == 6
            let rookFrom = sq(kingside ? 7 : 0, homeRank)
            let rookTo = sq(kingside ? 5 : 3, homeRank)
            if let rook = board[rookFrom] {
                board[rookFrom] = nil
                board[rookTo] = rook
            }
        }

        if moving.kind == .pawn, move.to.rank == promotionRank {
            let kind = move.promotion ?? .queen
            board[move.to] = Piece(color: moving.color, kind: kind, id: moving.id)
        } else {
            board[move.to] = moving
        }

        if moving.kind == .pawn, move.isDoublePawn {
            enPassant = move.from + dir * 8
        } else {
            enPassant = nil
        }

        if moving.kind == .pawn || captured != nil {
            halfmoveClock = 0
        } else {
            halfmoveClock += 1
        }

        if advanceTurn {
            sideToMove = sideToMove.opposite
            if sideToMove == .white { fullmoveNumber += 1 }
        }
        return captured
    }

    private mutating func clearRookRight(at square: Square, color: ChessColor) {
        switch square {
        case sq(0, 0): if color == .white { castling.whiteQueenside = false }
        case sq(7, 0): if color == .white { castling.whiteKingside = false }
        case sq(0, 7): if color == .black { castling.blackQueenside = false }
        case sq(7, 7): if color == .black { castling.blackKingside = false }
        default: break
        }
    }

    /// Removes castling rights whose king or rook no longer stands on its home square.
    /// Used after Power Chess moves that teleport or swap pieces.
    mutating func clearLostCastlingRights() {
        let whiteKing = board[sq(4, 0)]
        if whiteKing?.kind != .king || whiteKing?.color != .white {
            castling.whiteKingside = false
            castling.whiteQueenside = false
        }
        let blackKing = board[sq(4, 7)]
        if blackKing?.kind != .king || blackKing?.color != .black {
            castling.blackKingside = false
            castling.blackQueenside = false
        }
        let a1 = board[sq(0, 0)]
        if a1?.kind != .rook || a1?.color != .white { castling.whiteQueenside = false }
        let h1 = board[sq(7, 0)]
        if h1?.kind != .rook || h1?.color != .white { castling.whiteKingside = false }
        let a8 = board[sq(0, 7)]
        if a8?.kind != .rook || a8?.color != .black { castling.blackQueenside = false }
        let h8 = board[sq(7, 7)]
        if h8?.kind != .rook || h8?.color != .black { castling.blackKingside = false }
    }
}
