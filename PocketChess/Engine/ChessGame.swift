import Foundation

struct MoveRecord: Codable, Hashable, Identifiable {
    let id: Int
    let moveNumber: Int
    let color: ChessColor
    let move: Move
    let san: String
    let captured: Piece?
    let isCheck: Bool
    let isCheckmate: Bool

    var displayMove: String { "\(moveNumber).\(color == .white ? "" : "…") \(san)" }
}

/// Complete standard chess game state, including history, repetition tracking,
/// draw detection, resignation, timeout and undo for local play.
struct ChessGame: Codable {
    private(set) var position: ChessPosition
    private(set) var records: [MoveRecord]
    private(set) var status: GameStatus
    private(set) var repetitionCounts: [String: Int]
    private var nextRecordID: Int
    private var undoStack: [UndoState]

    private struct UndoState: Codable {
        let position: ChessPosition
        let records: [MoveRecord]
        let status: GameStatus
        let repetitionCounts: [String: Int]
        let nextRecordID: Int
    }

    init(fen: String = ChessPosition.startFEN) {
        let pos = ChessPosition(fen: fen)
        position = pos
        records = []
        status = .ongoing
        repetitionCounts = [ChessRules.positionKey(for: pos): 1]
        nextRecordID = 1
        undoStack = []
    }

    var legalMoves: [Move] {
        guard !status.isOver else { return [] }
        return ChessRules.legalMoves(in: position)
    }

    var sideToMove: ChessColor { position.sideToMove }
    var board: [Piece?] { position.board }
    var isCheck: Bool { status.isOver && status.kind != .checkmate ? false : ChessRules.isInCheck(position.sideToMove, in: position) }
    var moveNumber: Int { records.count + 1 }

    var checkedKingSquare: Square? {
        guard isCheck else { return nil }
        return position.kingSquare(for: position.sideToMove)
    }

    func legalMoves(from square: Square) -> [Move] {
        legalMoves.filter { $0.from == square }
    }

    var capturedByWhite: [Piece] {
        records.compactMap(\.captured).filter { $0.color == .black }
            .sorted { $0.kind.value > $1.kind.value }
    }

    var capturedByBlack: [Piece] {
        records.compactMap(\.captured).filter { $0.color == .white }
            .sorted { $0.kind.value > $1.kind.value }
    }

    var canUndo: Bool { !undoStack.isEmpty && !status.isOver }

    /// Applies a legal move. Returns nil for an illegal move or a finished game.
    @discardableResult
    mutating func make(move: Move) -> MoveRecord? {
        guard !status.isOver else { return nil }
        let legal = ChessRules.legalMoves(in: position)
        guard let legalMove = legal.first(where: {
            $0.from == move.from && $0.to == move.to && $0.promotion == move.promotion
        }) else { return nil }

        let prePosition = position
        let movingPiece = prePosition.board[legalMove.from]
        let stackEntry = UndoState(position: position, records: records, status: status,
                                   repetitionCounts: repetitionCounts, nextRecordID: nextRecordID)
        var next = position
        let captured = next.applyUnchecked(legalMove, advanceTurn: true)
        position = next

        let opponent = position.sideToMove
        let opponentMoves = ChessRules.legalMoves(in: position)
        let opponentInCheck = ChessRules.isInCheck(opponent, in: position)
        var newStatus = GameStatus.ongoing
        if opponentMoves.isEmpty {
            if opponentInCheck {
                newStatus = GameStatus(kind: .checkmate, winner: movingPiece?.color ?? opponent.opposite,
                                       reason: "checkmate")
            } else {
                newStatus = GameStatus(kind: .stalemate, winner: nil, reason: "stalemate")
            }
        } else if ChessRules.isInsufficientMaterial(in: position) {
            newStatus = GameStatus(kind: .insufficientMaterial, winner: nil, reason: "insufficient material")
        } else if position.halfmoveClock >= 100 {
            newStatus = GameStatus(kind: .fiftyMoveRule, winner: nil, reason: "fifty-move rule")
        } else {
            let key = ChessRules.positionKey(for: position)
            let count = (repetitionCounts[key] ?? 0) + 1
            repetitionCounts[key] = count
            if count >= 3 {
                newStatus = GameStatus(kind: .threefoldRepetition, winner: nil, reason: "threefold repetition")
            }
        }
        let isMate = newStatus.kind == .checkmate
        let san = ChessRules.san(move: legalMove, in: prePosition, captured: captured,
                                 isCheck: opponentInCheck, isCheckmate: isMate)
        let record = MoveRecord(id: nextRecordID, moveNumber: prePosition.fullmoveNumber,
                                color: movingPiece?.color ?? prePosition.sideToMove,
                                move: legalMove, san: san, captured: captured,
                                isCheck: opponentInCheck, isCheckmate: isMate)
        nextRecordID += 1
        records.append(record)
        undoStack.append(stackEntry)
        status = newStatus
        return record
    }

    @discardableResult
    mutating func make(from: Square, to: Square, promotion: PieceKind? = nil) -> MoveRecord? {
        let candidates = legalMoves.filter { $0.from == from && $0.to == to }
        guard !candidates.isEmpty else { return nil }
        if let promotion, let exact = candidates.first(where: { $0.promotion == promotion }) {
            return make(move: exact)
        }
        if candidates.count == 1 {
            return make(move: candidates[0])
        }
        // Promotion choice required. The UI calls make(move:) with the chosen piece.
        return nil
    }

    /// Returns true when a promotion choice is required for this from/to pair.
    func promotionOptions(from: Square, to: Square) -> [Move] {
        legalMoves.filter { $0.from == from && $0.to == to && $0.promotion != nil }
    }

    @discardableResult
    mutating func undo() -> Bool {
        // Only take back moves in an unfinished game.
        guard !status.isOver, let last = undoStack.popLast() else { return false }
        position = last.position
        records = last.records
        status = last.status
        repetitionCounts = last.repetitionCounts
        nextRecordID = last.nextRecordID
        return true
    }

    mutating func resign(by color: ChessColor) {
        guard !status.isOver else { return }
        status = GameStatus(kind: .resigned, winner: color.opposite, reason: "resignation")
    }

    mutating func agreeDraw() {
        guard !status.isOver else { return }
        status = GameStatus(kind: .drawAgreed, winner: nil, reason: "agreement")
    }

    mutating func claimTimeout(loser: ChessColor) {
        guard !status.isOver else { return }
        status = GameStatus(kind: .timeout, winner: loser.opposite, reason: "timeout")
    }
}

// MARK: - Perft (used by automated rules tests)

extension ChessGame {
    /// Counts leaf nodes of the legal move tree. Used for rules verification.
    static func perft(fen: String = ChessPosition.startFEN, depth: Int) -> Int {
        func count(_ position: ChessPosition, _ d: Int) -> Int {
            if d == 0 { return 1 }
            let moves = ChessRules.legalMoves(in: position)
            if d == 1 { return moves.count }
            var total = 0
            for move in moves {
                var next = position
                _ = next.applyUnchecked(move, advanceTurn: true)
                total += count(next, d - 1)
            }
            return total
        }
        return count(ChessPosition(fen: fen), depth)
    }
}
