import Foundation

// MARK: - Power Chess value types

enum PowerEffectKind: String, Codable, Hashable {
    case royalShield
    case colorControl
    case castleWall
}

struct PowerEffect: Codable, Hashable, Identifiable {
    var id: Int
    var kind: PowerEffectKind
    var owner: ChessColor
    /// Removed when completedTurns reaches this value (after opponent's next turn).
    var expiresAtTurn: Int
    var squares: [Square]
    var pieceIDs: [Int]

    init(id: Int, kind: PowerEffectKind, owner: ChessColor, expiresAtTurn: Int,
         squares: [Square] = [], pieceIDs: [Int] = []) {
        self.id = id
        self.kind = kind
        self.owner = owner
        self.expiresAtTurn = expiresAtTurn
        self.squares = squares
        self.pieceIDs = pieceIDs
    }
}

struct PowerEvent: Codable, Hashable, Identifiable {
    var id: Int
    var moveNumber: Int
    var color: ChessColor
    var title: String
    var notation: String
    var cardID: String?
    var isCard: Bool
    var squares: [Square]
    var parity: Int?
    var isCheck: Bool
    var isCheckmate: Bool

    var suffix: String { isCheckmate ? "#" : isCheck ? "+" : "" }
    var displayNotation: String { notation + suffix }
}

struct PendingPowerAction: Codable, Equatable {
    var cardID: String
    var actor: ChessColor
    var step: Int
    var prompt: String
    var validSquares: [Square]
    var options: [String]
    var optionLabels: [String]
    var allowsFinish: Bool
    var chosenSquares: [Square]
    var origin: Square?
    var firstTarget: Square?
    var rayIndex: Int?
    var selectedKind: String?
}

enum PowerRuleError: LocalizedError, Equatable {
    case gameOver
    case cardInProgress
    case noCardInProgress
    case cardNotInHand
    case cardAlreadyUsed
    case illegalMove
    case promotionRequired
    case noValidTarget(String)
    case invalidTarget(String)
    case invalidChoice
    case cannotFinishNow

    var errorDescription: String? {
        switch self {
        case .gameOver: return "The game is already over."
        case .cardInProgress: return "Finish or cancel the active Power Card first."
        case .noCardInProgress: return "No Power Card is waiting for a target."
        case .cardNotInHand: return "That card is not in your deck."
        case .cardAlreadyUsed: return "That card has already been used this game."
        case .illegalMove: return "That move is not legal."
        case .promotionRequired: return "Choose a piece to promote to."
        case .noValidTarget(let message): return message
        case .invalidTarget(let message): return message
        case .invalidChoice: return "That choice is not available."
        case .cannotFinishNow: return "The current effect cannot finish yet."
        }
    }
}

private struct PowerBackup: Codable {
    let position: ChessPosition
    let capturedByWhite: [Piece]
    let capturedByBlack: [Piece]
}

private struct WallSegment {
    let start: Square
    let end: Square
    let squares: [Square]
}

private struct DominanceRay {
    let dx: Int
    let dy: Int
    let first: Square
    let second: Square?
    let finishAtFirstSafe: Bool
    let finishAtSecondSafe: Bool
}

private struct ForkOption {
    let move: Move
    let secondTargets: [Square]
}

/// Complete Power Chess state. Standard chess lives in `ChessGame` and is never
/// modified by Power Chess rules. Every action is validated here, on the host.
struct PowerChessGame: Codable {
    private(set) var position: ChessPosition
    private(set) var status: GameStatus
    private(set) var hands: PlayerHands
    private(set) var effects: [PowerEffect]
    private(set) var capturedByWhite: [Piece]
    private(set) var capturedByBlack: [Piece]
    private(set) var events: [PowerEvent]
    private(set) var pending: PendingPowerAction?
    private(set) var completedTurns: Int
    private(set) var repetitionCounts: [String: Int]
    private var nextID: Int
    private var backup: PowerBackup?

    private static let diagonalDirs: [(Int, Int)] = [(-1, -1), (-1, 1), (1, -1), (1, 1)]
    private static let convertKinds: [PieceKind] = [.queen, .rook, .bishop, .knight]

    init(whiteDeck: [String] = PowerDeckBuilder.quickDeck(),
         blackDeck: [String] = PowerDeckBuilder.quickDeck(),
         fen: String = ChessPosition.startFEN) {
        self.position = ChessPosition(fen: fen)
        self.status = .ongoing
        self.hands = PlayerHands(
            white: whiteDeck.map { PowerCardState(cardID: $0, used: false) },
            black: blackDeck.map { PowerCardState(cardID: $0, used: false) }
        )
        self.effects = []
        self.capturedByWhite = []
        self.capturedByBlack = []
        self.events = []
        self.pending = nil
        self.completedTurns = 0
        self.repetitionCounts = [:]
        self.nextID = 1
        self.backup = nil
        self.repetitionCounts[repetitionKey()] = 1
    }

    // MARK: - Read-only state helpers

    var board: [Piece?] { position.board }
    var sideToMove: ChessColor { position.sideToMove }
    var lastEvent: PowerEvent? { events.last }

    /// Normal legal moves for the side to move. Empty while a card awaits input.
    var legalMoves: [Move] {
        guard !status.isOver, pending == nil else { return [] }
        return ChessRules.legalMoves(in: position, context: context)
    }

    var legalMovesForDisplay: [Move] { legalMoves }

    var walls: Set<Square> {
        var result: Set<Square> = []
        for effect in effects where effect.kind == .castleWall {
            result.formUnion(effect.squares)
        }
        return result
    }

    var context: RuleContext {
        var ctx = RuleContext()
        for effect in effects {
            switch effect.kind {
            case .castleWall:
                ctx.walls.formUnion(effect.squares)
            case .colorControl:
                ctx.protectedPieceIDs[effect.owner, default: []].formUnion(effect.pieceIDs)
            case .royalShield:
                break
            }
        }
        return ctx
    }

    var protectedSquaresByColor: [Int: [Square]] {
        var result: [Int: [Square]] = [:]
        let ctx = context
        for effect in effects where effect.kind == .colorControl {
            let ids = Set(effect.pieceIDs)
            let squares = (0..<64).filter { i in
                guard let piece = position.board[i] else { return false }
                return piece.color == effect.owner && ids.contains(piece.id)
            }
            result[effect.owner == .white ? 0 : 1] = squares
        }
        return result
    }

    func isInCheck(_ color: ChessColor) -> Bool {
        ChessRules.isInCheck(color, in: position, context: context)
    }

    var checkedKingSquare: Square? {
        guard isInCheck(position.sideToMove) else { return nil }
        return position.kingSquare(for: position.sideToMove)
    }

    func cardState(_ cardID: String, for color: ChessColor) -> PowerCardState? {
        hands.state(of: cardID, for: color)
    }

    func isCardAvailable(_ cardID: String, for color: ChessColor) -> Bool {
        guard let state = hands.state(of: cardID, for: color) else { return false }
        return !state.used
    }

    func hasRoyalShield(_ color: ChessColor) -> Bool {
        effects.contains { $0.kind == .royalShield && $0.owner == color }
    }

    func effectiveProtectedPieceIDs(for color: ChessColor) -> Set<Int> {
        context.protectedPieceIDs[color] ?? []
    }

    // MARK: - Generic helpers

    private func repetitionKey() -> String {
        let ctx = context
        let wallKey = ctx.walls.sorted().map(String.init).joined(separator: ",")
        let protectedKey = ChessColor.allCases.map { color -> String in
            let ids = (ctx.protectedPieceIDs[color] ?? []).sorted().map(String.init).joined(separator: ".")
            return "\(color.rawValue):\(ids)"
        }.joined(separator: ";")
        let shieldKey = effects.filter { $0.kind == .royalShield }.map { "\($0.owner.rawValue):\($0.expiresAtTurn)" }.sorted().joined(separator: ",")
        let wallExpiry = effects.filter { $0.kind == .castleWall }.map { "\($0.squares.sorted().map(String.init).joined(separator: ".")):\($0.expiresAtTurn)" }.sorted().joined(separator: ",")
        let colourExpiry = effects.filter { $0.kind == .colorControl }.map { "\($0.owner.rawValue):\($0.expiresAtTurn)" }.sorted().joined(separator: ",")
        return "\(ChessRules.positionKey(for: position))|w:\(wallKey)|p:\(protectedKey)|s:\(shieldKey)|we:\(wallExpiry)|ce:\(colourExpiry)"
    }

    private func kingSafe(_ color: ChessColor, in pos: ChessPosition, context ctx: RuleContext? = nil) -> Bool {
        guard let king = pos.kingSquare(for: color) else { return true }
        return !ChessRules.isSquareAttacked(king, by: color.opposite, in: pos, context: ctx ?? context)
    }

    private func ownSquares(_ color: ChessColor, _ kind: PieceKind, in pos: ChessPosition? = nil) -> [Square] {
        let p = pos ?? position
        return (0..<64).filter { p.board[$0]?.color == color && p.board[$0]?.kind == kind }
    }

    private func targetableEnemy(at square: Square, actor: ChessColor, in pos: ChessPosition? = nil,
                                 context ctx: RuleContext? = nil) -> Piece? {
        let p = pos ?? position
        let c = ctx ?? context
        guard let piece = p.board[square], piece.color == actor.opposite, piece.kind != .king else { return nil }
        guard !c.isProtected(piece) else { return nil }
        return piece
    }

    private func afterMove(_ move: Move, from pos: ChessPosition) -> ChessPosition {
        var next = pos
        _ = next.applyUnchecked(move, advanceTurn: false)
        return next
    }

    private func standardMoves(from square: Square, actor: ChessColor,
                               in pos: ChessPosition? = nil, context ctx: RuleContext? = nil) -> [Move] {
        let p = pos ?? position
        let c = ctx ?? context
        guard p.board[square]?.color == actor else { return [] }
        return ChessRules.legalMoves(in: p, for: actor, context: c).filter { $0.from == square }
    }

    private func capturedPieces(of color: ChessColor) -> [Piece] {
        color == .white ? capturedByBlack : capturedByWhite
    }

    private mutating func addCaptured(_ piece: Piece, by capturer: ChessColor) {
        if capturer == .white { capturedByWhite.append(piece) } else { capturedByBlack.append(piece) }
    }

    private mutating func removeOneCaptured(kind: PieceKind, from color: ChessColor) -> Piece? {
        if color == .white {
            guard let index = capturedByBlack.firstIndex(where: { $0.kind == kind }) else { return nil }
            return capturedByBlack.remove(at: index)
        } else {
            guard let index = capturedByWhite.firstIndex(where: { $0.kind == kind }) else { return nil }
            return capturedByWhite.remove(at: index)
        }
    }

    private mutating func addEffect(kind: PowerEffectKind, owner: ChessColor, squares: [Square] = [],
                                    pieceIDs: [Int] = [], expiresAtTurn: Int) {
        let effect = PowerEffect(id: nextID, kind: kind, owner: owner, expiresAtTurn: expiresAtTurn,
                                 squares: squares, pieceIDs: pieceIDs)
        nextID += 1
        effects.append(effect)
    }

    private mutating func setPending(_ action: PendingPowerAction) {
        pending = action
    }

    private func makeEvent(actor: ChessColor, title: String, notation: String, cardID: String?,
                           squares: [Square], parity: Int? = nil) -> PowerEvent {
        PowerEvent(id: 0, moveNumber: position.fullmoveNumber, color: actor, title: title,
                   notation: notation, cardID: cardID, isCard: cardID != nil, squares: squares,
                   parity: parity, isCheck: false, isCheckmate: false)
    }

    private mutating func saveBackup() {
        if backup == nil {
            backup = PowerBackup(position: position, capturedByWhite: capturedByWhite, capturedByBlack: capturedByBlack)
        }
    }

    private mutating func markUsed(_ cardID: String, actor: ChessColor) {
        guard let index = hands[actor].firstIndex(where: { $0.cardID == cardID }) else { return }
        hands[actor][index].used = true
    }

    private mutating func completeCard(_ event: PowerEvent, actor: ChessColor) {
        if let cardID = event.cardID { markUsed(cardID, actor: actor) }
        var ev = event
        finishTurn(event: &ev, actor: actor, turnAlreadyAdvanced: false)
    }

    private mutating func finishTurn(event: inout PowerEvent, actor: ChessColor, turnAlreadyAdvanced: Bool) {
        if !turnAlreadyAdvanced {
            position.sideToMove = actor.opposite
            if position.sideToMove == .white { position.fullmoveNumber += 1 }
        }
        completedTurns += 1
        // Effects last through the opponent's next complete turn. After that turn
        // finishes, completedTurns reaches expiresAtTurn and the effect is removed.
        effects.removeAll { $0.expiresAtTurn <= completedTurns }

        let opponent = actor.opposite
        let legal = ChessRules.legalMoves(in: position, context: context)
        let opponentInCheck = ChessRules.isInCheck(opponent, in: position, context: context)
        if legal.isEmpty {
            status = opponentInCheck
                ? GameStatus(kind: .checkmate, winner: actor, reason: "checkmate")
                : GameStatus(kind: .stalemate, winner: nil, reason: "stalemate")
        } else if position.halfmoveClock >= 100 {
            status = GameStatus(kind: .fiftyMoveRule, winner: nil, reason: "fifty-move rule")
        } else {
            let key = repetitionKey()
            let count = (repetitionCounts[key] ?? 0) + 1
            repetitionCounts[key] = count
            if count >= 3 {
                status = GameStatus(kind: .threefoldRepetition, winner: nil, reason: "threefold repetition")
            }
        }
        event.id = nextID
        nextID += 1
        event.isCheck = opponentInCheck
        event.isCheckmate = status.kind == .checkmate
        events.append(event)
        pending = nil
        backup = nil
    }

    // MARK: - Normal moves

    @discardableResult
    mutating func makeMove(from: Square, to: Square, promotion: PieceKind? = nil) throws -> PowerEvent {
        guard !status.isOver else { throw PowerRuleError.gameOver }
        guard pending == nil else { throw PowerRuleError.cardInProgress }
        let actor = position.sideToMove
        let candidates = ChessRules.legalMoves(in: position, for: actor, context: context)
            .filter { $0.from == from && $0.to == to }
        guard !candidates.isEmpty else { throw PowerRuleError.illegalMove }
        let move: Move
        if let promotion {
            guard let exact = candidates.first(where: { $0.promotion == promotion }) else {
                throw PowerRuleError.illegalMove
            }
            move = exact
        } else if candidates.count == 1 {
            move = candidates[0]
        } else if candidates.allSatisfy({ $0.promotion == nil }) {
            move = candidates[0]
        } else {
            throw PowerRuleError.promotionRequired
        }
        let pre = position
        let captured = position.applyUnchecked(move, advanceTurn: true)
        if let captured { addCaptured(captured, by: actor) }
        let notation = ChessRules.san(move: move, in: pre, captured: captured, isCheck: false, isCheckmate: false)
        var event = makeEvent(actor: actor, title: notation, notation: notation, cardID: nil, squares: [from, to])
        event.moveNumber = pre.fullmoveNumber
        finishTurn(event: &event, actor: actor, turnAlreadyAdvanced: true)
        return event
    }

    // MARK: - Card selection and input

    mutating func beginCard(_ cardID: String) throws {
        guard !status.isOver else { throw PowerRuleError.gameOver }
        guard pending == nil else { throw PowerRuleError.cardInProgress }
        let actor = position.sideToMove
        guard let cardState = hands.state(of: cardID, for: actor), PowerCardCatalog.card(cardID) != nil else {
            throw PowerRuleError.cardNotInHand
        }
        guard !cardState.used else { throw PowerRuleError.cardAlreadyUsed }

        switch cardID {
        case "king_royal_shield":
            guard let kingSq = ownSquares(actor, .king).first else {
                throw PowerRuleError.noValidTarget("You need a king to use Royal Shield.")
            }
            addEffect(kind: .royalShield, owner: actor, expiresAtTurn: completedTurns + 2)
            position.halfmoveClock += 1
            let event = makeEvent(actor: actor, title: "Royal Shield", notation: "Royal Shield · king warded",
                                  cardID: cardID, squares: [kingSq])
            completeCard(event, actor: actor)

        case "king_royal_retreat":
            guard let kingSq = ownSquares(actor, .king).first else {
                throw PowerRuleError.noValidTarget("You need a king to use Royal Retreat.")
            }
            let dests = royalRetreatDestinations(actor: actor, kingSq: kingSq)
            guard !dests.isEmpty else {
                throw PowerRuleError.noValidTarget("Your king has no safe empty square to retreat to.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose an empty square for your king.",
                                          validSquares: dests, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [kingSq], origin: kingSq,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "king_emergency_call":
            let available = capturedPieces(of: actor).filter { $0.kind != .king }
            let kinds = PieceKind.allCases.filter { kind in
                kind != .king && available.contains(where: { $0.kind == kind }) &&
                emergencyPlacements(for: available.first(where: { $0.kind == kind })!, actor: actor).count > 0
            }.sorted { $0.value > $1.value }
            guard !kinds.isEmpty else {
                throw PowerRuleError.noValidTarget("No captured piece can return to a safe square on your half.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a captured piece to bring back.",
                                          validSquares: [], options: kinds.map(\.rawValue),
                                          optionLabels: kinds.map(\.name), allowsFinish: false,
                                          chosenSquares: [], origin: nil, firstTarget: nil,
                                          rayIndex: nil, selectedKind: nil))

        case "king_last_stand":
            let movers = lastStandMovers(actor: actor)
            guard !movers.isEmpty else {
                throw PowerRuleError.noValidTarget("Last Stand needs a sliding check with a friendly piece able to block it.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a friendly piece to move into the line of check.",
                                          validSquares: movers, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "rook_rooks_sprint":
            let rooks = ownSquares(actor, .rook).filter { !sprintFirstMoves(rookSq: $0, actor: actor).isEmpty }
            guard !rooks.isEmpty else {
                throw PowerRuleError.noValidTarget("No rook can make two legal moves this turn.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a rook for Rook's Sprint.",
                                          validSquares: rooks, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "rook_castle_wall":
            let segments = wallSegments(actor: actor)
            let starts = Array(Set(segments.map(\.start))).sorted()
            guard !starts.isEmpty else {
                throw PowerRuleError.noValidTarget("There is no safe straight line of empty squares for a wall.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose where to start a wall (up to 3 straight squares).",
                                          validSquares: starts, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "rook_cannon":
            let rooks = ownSquares(actor, .rook).filter { !cannonTargets(rookSq: $0, actor: actor).isEmpty }
            guard !rooks.isEmpty else {
                throw PowerRuleError.noValidTarget("No rook has a valid cannon target on its rank or file.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose the rook that will fire.",
                                          validSquares: rooks, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "rook_teleport":
            let rooks = ownSquares(actor, .rook).filter { !teleportDests(rookSq: $0, actor: actor).isEmpty }
            guard !rooks.isEmpty else {
                throw PowerRuleError.noValidTarget("No rook has a safe empty square to teleport to.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a rook to teleport.",
                                          validSquares: rooks, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "queen_sniper":
            guard let queenSq = ownSquares(actor, .queen).first else {
                throw PowerRuleError.noValidTarget("You need a queen on the board to use Sniper.")
            }
            let targets = (0..<64).filter { target in
                guard targetableEnemy(at: target, actor: actor) != nil else { return false }
                var next = position
                next.board[target] = nil
                return kingSafe(actor, in: next)
            }
            guard !targets.isEmpty else {
                throw PowerRuleError.noValidTarget("No enemy piece can be sniped safely.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose any enemy piece to snipe. Your queen stays in place.",
                                          validSquares: targets, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: queenSq,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "queen_queens_gambit":
            let queens = ownSquares(actor, .queen).filter { !gambitDests(queenSq: $0, actor: actor).isEmpty }
            guard !queens.isEmpty else {
                throw PowerRuleError.noValidTarget("No queen has a safe knight-jump destination.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a queen for the gambit.",
                                          validSquares: queens, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "queen_royal_dominance":
            let queens = ownSquares(actor, .queen).filter { !dominanceRays(queenSq: $0, actor: actor).isEmpty }
            guard !queens.isEmpty else {
                throw PowerRuleError.noValidTarget("No queen has a clear line to capture an enemy piece.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a queen for Royal Dominance.",
                                          validSquares: queens, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "queen_chaos_move":
            let queens = ownSquares(actor, .queen).filter { !chaosDests(queenSq: $0, actor: actor).isEmpty }
            guard !queens.isEmpty else {
                throw PowerRuleError.noValidTarget("No queen can make a safe chaos move.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a queen to unleash chaos.",
                                          validSquares: queens, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "bishop_long_shot":
            guard let bishopSq = ownSquares(actor, .bishop).first else {
                throw PowerRuleError.noValidTarget("You need a bishop on the board to use Long Shot.")
            }
            let diagonals = Set((0..<8).map { $0 * 9 } + (0..<8).map { 7 + $0 * 7 })
            let targets = (0..<64).filter { target in
                guard diagonals.contains(target), targetableEnemy(at: target, actor: actor) != nil else { return false }
                var next = position
                next.board[target] = nil
                return kingSafe(actor, in: next)
            }
            guard !targets.isEmpty else {
                throw PowerRuleError.noValidTarget("No enemy piece on a long diagonal can be captured safely.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose an enemy piece on either long diagonal.",
                                          validSquares: targets, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: bishopSq,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "bishop_portal":
            let bishops = ownSquares(actor, .bishop).filter { !portalDests(bishopSq: $0, actor: actor).isEmpty }
            guard !bishops.isEmpty else {
                throw PowerRuleError.noValidTarget("No bishop has a safe empty square of its own colour.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a bishop to send through a portal.",
                                          validSquares: bishops, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "bishop_diagonal_barrage":
            let bishops = ownSquares(actor, .bishop).filter { !barrageFirstTargets(bishopSq: $0, actor: actor).isEmpty }
            guard !bishops.isEmpty else {
                throw PowerRuleError.noValidTarget("No bishop can hit an enemy piece along an open diagonal.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a bishop for Diagonal Barrage.",
                                          validSquares: bishops, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "bishop_color_control":
            let bishops = ownSquares(actor, .bishop)
            guard !bishops.isEmpty else {
                throw PowerRuleError.noValidTarget("You need a bishop to choose a protected square colour.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a bishop. Its square colour decides which pieces are shielded.",
                                          validSquares: bishops, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "knight_knight_jump":
            let knights = ownSquares(actor, .knight).filter { !knightJumpDests(knightSq: $0, actor: actor).isEmpty }
            guard !knights.isEmpty else {
                throw PowerRuleError.noValidTarget("No knight has a safe square within three spaces.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a knight to jump.",
                                          validSquares: knights, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "knight_double_jump":
            let knights = ownSquares(actor, .knight).filter { !doubleJumpFirstMoves(knightSq: $0, actor: actor).isEmpty }
            guard !knights.isEmpty else {
                throw PowerRuleError.noValidTarget("No knight can make two legal moves this turn.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a knight for Double Jump.",
                                          validSquares: knights, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "knight_fork":
            let knights = ownSquares(actor, .knight).filter { !forkOptions(knightSq: $0, actor: actor).isEmpty }
            guard !knights.isEmpty else {
                throw PowerRuleError.noValidTarget("No knight can capture a piece and fork a second piece.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a knight for the fork.",
                                          validSquares: knights, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "knight_swap":
            let knights = ownSquares(actor, .knight).filter { !swapTargets(knightSq: $0, actor: actor).isEmpty }
            guard !knights.isEmpty else {
                throw PowerRuleError.noValidTarget("No knight can swap safely with another piece.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a knight to swap.",
                                          validSquares: knights, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "pawn_en_passant":
            let moves = enPassantMoves(actor: actor)
            guard !moves.isEmpty else {
                throw PowerRuleError.noValidTarget("No enemy pawn just moved two squares into an en passant capture.")
            }
            let froms = Array(Set(moves.map(\.from))).sorted()
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose the pawn that will capture en passant.",
                                          validSquares: froms, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "pawn_promotion_boost":
            let pawns = ownSquares(actor, .pawn).filter { pawnSq in
                guard let pawn = position.board[pawnSq] else { return false }
                return Self.convertKinds.contains { kind in
                    var next = position
                    next.board[pawnSq] = Piece(color: actor, kind: kind, id: pawn.id)
                    return kingSafe(actor, in: next)
                }
            }
            guard !pawns.isEmpty else {
                throw PowerRuleError.noValidTarget("No pawn can be promoted safely right now.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a pawn to transform.",
                                          validSquares: pawns, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "pawn_pawn_rush":
            let pawns = ownSquares(actor, .pawn).filter { rushTarget(pawnSq: $0, actor: actor) != nil }
            guard !pawns.isEmpty else {
                throw PowerRuleError.noValidTarget("No pawn has two empty squares ahead and a safe path.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose a pawn to rush two squares.",
                                          validSquares: pawns, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        case "pawn_sacrifice":
            let pawns = ownSquares(actor, .pawn).filter { !sacrificeTargets(pawnSq: $0, actor: actor).isEmpty }
            guard !pawns.isEmpty else {
                throw PowerRuleError.noValidTarget("No pawn can be sacrificed safely to remove an enemy piece.")
            }
            setPending(PendingPowerAction(cardID: cardID, actor: actor, step: 0,
                                          prompt: "Choose the pawn to sacrifice.",
                                          validSquares: pawns, options: [], optionLabels: [],
                                          allowsFinish: false, chosenSquares: [], origin: nil,
                                          firstTarget: nil, rayIndex: nil, selectedKind: nil))

        default:
            throw PowerRuleError.cardNotInHand
        }
    }

    mutating func inputSquare(_ square: Square) throws {
        guard !status.isOver else { throw PowerRuleError.gameOver }
        guard var action = pending else { throw PowerRuleError.noCardInProgress }
        guard action.validSquares.contains(square) else {
            throw PowerRuleError.invalidTarget("\(square.squareName) is not a valid target for \(PowerCardCatalog.card(action.cardID)?.name ?? "this card").")
        }
        let actor = action.actor
        let cardName = PowerCardCatalog.card(action.cardID)?.name ?? "Card"

        switch action.cardID {
        // MARK: King cards
        case "king_royal_retreat":
            guard action.step == 0, let origin = action.origin, let king = position.board[origin] else {
                throw PowerRuleError.invalidTarget("The king is no longer available.")
            }
            // Valid destinations were checked when the card was opened. Re-check for safety.
            var next = position
            next.board[origin] = nil
            next.board[square] = king
            guard kingSafe(actor, in: next) else {
                throw PowerRuleError.invalidTarget("The king would be in check on that square.")
            }
            position = next
            position.clearLostCastlingRights()
            position.halfmoveClock += 1
            let event = makeEvent(actor: actor, title: cardName,
                                  notation: "Royal Retreat · K\(origin.squareName)–\(square.squareName)",
                                  cardID: action.cardID, squares: [origin, square])
            completeCard(event, actor: actor)

        case "king_emergency_call":
            guard action.step == 1, let kindRaw = action.selectedKind, let kind = PieceKind(rawValue: kindRaw) else {
                throw PowerRuleError.invalidTarget("Choose a captured piece first.")
            }
            guard let captured = removeOneCaptured(kind: kind, from: actor) else {
                throw PowerRuleError.invalidTarget("That captured piece is no longer in your reserve.")
            }
            var revived = captured
            revived = Piece(color: actor, kind: kind, id: captured.id)
            position.board[square] = revived
            position.halfmoveClock += 1
            clearLostCastlingRightsIfAny()
            let event = makeEvent(actor: actor, title: cardName,
                                  notation: "Emergency Call · \(kind.name) returns on \(square.squareName)",
                                  cardID: action.cardID, squares: [square])
            completeCard(event, actor: actor)

        case "king_last_stand":
            if action.step == 0 {
                let dests = lastStandDests(from: square, actor: actor)
                guard !dests.isEmpty else {
                    throw PowerRuleError.noValidTarget("That piece cannot block the check safely.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = dests
                action.prompt = "Choose an empty square between the attacker and your king."
                pending = action
            } else {
                guard action.step == 1, let origin = action.origin, let piece = position.board[origin] else {
                    throw PowerRuleError.invalidTarget("The blocking piece is no longer available.")
                }
                var next = position
                next.board[origin] = nil
                next.board[square] = piece
                guard kingSafe(actor, in: next) else {
                    throw PowerRuleError.invalidTarget("That block leaves your king in check.")
                }
                position = next
                position.clearLostCastlingRights()
                position.halfmoveClock += 1
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Last Stand · \(piece.kind.name) \(origin.squareName)–\(square.squareName)",
                                      cardID: action.cardID, squares: [origin, square])
                completeCard(event, actor: actor)
            }

        // MARK: Rook cards
        case "rook_rooks_sprint":
            if action.step == 0 {
                let firsts = sprintFirstMoves(rookSq: square, actor: actor)
                guard !firsts.isEmpty else {
                    throw PowerRuleError.noValidTarget("That rook cannot make a second legal move.")
                }
                action.step = 1
                action.origin = square
                action.chosenSquares = [square]
                action.validSquares = firsts.map(\.to)
                action.prompt = "Choose the rook's first move."
                pending = action
            } else if action.step == 1 {
                guard let origin = action.origin else { throw PowerRuleError.invalidTarget("No rook selected.") }
                let firsts = sprintFirstMoves(rookSq: origin, actor: actor)
                guard let move = firsts.first(where: { $0.to == square }) else {
                    throw PowerRuleError.invalidTarget("That first rook move is not valid.")
                }
                saveBackup()
                let captured = position.applyUnchecked(move, advanceTurn: false)
                if let captured { addCaptured(captured, by: actor) }
                action.chosenSquares = [origin, square]
                action.origin = square
                action.step = 2
                action.validSquares = standardMoves(from: square, actor: actor).map(\.to)
                action.prompt = "Choose the rook's second move. It may capture."
                pending = action
            } else if action.step == 2 {
                guard let rookSq = action.origin, action.chosenSquares.count >= 2 else {
                    throw PowerRuleError.invalidTarget("No rook is sprinting.")
                }
                guard let move = standardMoves(from: rookSq, actor: actor).first(where: { $0.to == square }) else {
                    throw PowerRuleError.invalidTarget("That second rook move is not valid.")
                }
                let captured = position.applyUnchecked(move, advanceTurn: false)
                if let captured { addCaptured(captured, by: actor) }
                let path = [action.chosenSquares[0], action.chosenSquares[1], square]
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Rook's Sprint · R\(path.map(\.squareName).joined(separator: "–"))",
                                      cardID: action.cardID, squares: path)
                completeCard(event, actor: actor)
            }

        case "rook_castle_wall":
            let segments = wallSegments(actor: actor)
            if action.step == 0 {
                let ends = segments.filter { $0.start == square }.map(\.end)
                guard !ends.isEmpty else {
                    throw PowerRuleError.noValidTarget("No legal wall starts on that square.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = Array(Set(ends)).sorted()
                action.prompt = "Choose the other end, or tap the same square for a one-square wall."
                pending = action
            } else {
                guard action.step == 1, let start = action.origin,
                      let segment = segments.first(where: { $0.start == start && $0.end == square }) else {
                    throw PowerRuleError.invalidTarget("That wall placement is not valid.")
                }
                addEffect(kind: .castleWall, owner: actor, squares: segment.squares,
                          expiresAtTurn: completedTurns + 2)
                position.halfmoveClock += 1
                let label = segment.squares.map(\.squareName).joined(separator: "–")
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Castle Wall · \(label)",
                                      cardID: action.cardID, squares: segment.squares)
                completeCard(event, actor: actor)
            }

        case "rook_cannon":
            if action.step == 0 {
                let targets = cannonTargets(rookSq: square, actor: actor)
                guard !targets.isEmpty else {
                    throw PowerRuleError.noValidTarget("That rook has no valid cannon target.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = targets
                action.prompt = "Choose an enemy piece on the rook's rank or file."
                pending = action
            } else {
                guard action.step == 1, let rookSq = action.origin,
                      let target = targetableEnemy(at: square, actor: actor) else {
                    throw PowerRuleError.invalidTarget("That cannon target is no longer valid.")
                }
                saveBackup()
                position.board[square] = nil
                addCaptured(target, by: actor)
                position.halfmoveClock = 0
                position.clearLostCastlingRights()
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Rook Cannon · \(target.kind.name) on \(square.squareName) captured",
                                      cardID: action.cardID, squares: [rookSq, square])
                completeCard(event, actor: actor)
            }

        case "rook_teleport":
            if action.step == 0 {
                let dests = teleportDests(rookSq: square, actor: actor)
                guard !dests.isEmpty else {
                    throw PowerRuleError.noValidTarget("That rook has no safe destination.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = dests
                action.prompt = "Choose an empty square for the rook."
                pending = action
            } else {
                guard action.step == 1, let origin = action.origin, let rook = position.board[origin] else {
                    throw PowerRuleError.invalidTarget("The rook is no longer available.")
                }
                var next = position
                next.board[origin] = nil
                next.board[square] = rook
                guard kingSafe(actor, in: next) else {
                    throw PowerRuleError.invalidTarget("That teleport would leave your king in check.")
                }
                position = next
                position.clearLostCastlingRights()
                position.halfmoveClock += 1
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Rook Teleport · R\(origin.squareName)–\(square.squareName)",
                                      cardID: action.cardID, squares: [origin, square])
                completeCard(event, actor: actor)
            }

        // MARK: Queen cards
        case "queen_sniper":
            guard let queenSq = action.origin, let target = targetableEnemy(at: square, actor: actor) else {
                throw PowerRuleError.invalidTarget("That sniper target is not valid.")
            }
            saveBackup()
            position.board[square] = nil
            addCaptured(target, by: actor)
            position.halfmoveClock = 0
            position.clearLostCastlingRights()
            let event = makeEvent(actor: actor, title: cardName,
                                  notation: "Sniper · \(target.kind.name) on \(square.squareName) captured",
                                  cardID: action.cardID, squares: [queenSq, square])
            completeCard(event, actor: actor)

        case "queen_queens_gambit":
            if action.step == 0 {
                let dests = gambitDests(queenSq: square, actor: actor)
                guard !dests.isEmpty else {
                    throw PowerRuleError.noValidTarget("That queen has no safe knight-jump destination.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = dests
                action.prompt = "Choose a square a knight's move away."
                pending = action
            } else {
                guard action.step == 1, let origin = action.origin else {
                    throw PowerRuleError.invalidTarget("No queen selected.")
                }
                let move = Move(from: origin, to: square)
                let captured = position.applyUnchecked(move, advanceTurn: false)
                if let captured { addCaptured(captured, by: actor) }
                position.clearLostCastlingRights()
                let captureMark = captured == nil ? "" : "×"
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Queen's Gambit · Q\(origin.squareName)\(captureMark)\(square.squareName)",
                                      cardID: action.cardID, squares: [origin, square])
                completeCard(event, actor: actor)
            }

        case "queen_royal_dominance":
            if action.step == 0 {
                let rays = dominanceRays(queenSq: square, actor: actor)
                guard !rays.isEmpty else {
                    throw PowerRuleError.noValidTarget("That queen has no valid dominance ray.")
                }
                action.step = 1
                action.origin = square
                action.chosenSquares = [square]
                action.validSquares = Array(Set(rays.map(\.first))).sorted()
                action.prompt = "Choose the first enemy piece along a queen line."
                pending = action
            } else if action.step == 1 {
                guard let queenSq = action.origin, let queen = position.board[queenSq] else {
                    throw PowerRuleError.invalidTarget("The queen is no longer available.")
                }
                let rays = dominanceRays(queenSq: queenSq, actor: actor)
                guard let ray = rays.first(where: { $0.first == square }),
                      let firstCaptured = position.board[square] else {
                    throw PowerRuleError.invalidTarget("That first target is not valid.")
                }
                saveBackup()
                position.board[square] = nil
                addCaptured(firstCaptured, by: actor)
                position.board[queenSq] = nil
                position.board[square] = queen
                position.halfmoveClock = 0
                position.clearLostCastlingRights()

                let finishAtFirst = kingSafe(actor, in: position)
                // Find a possible second target further along the same ray.
                var second: Square? = nil
                var f = square.file + ray.dx, r = square.rank + ray.dy
                while f >= 0 && f < 8 && r >= 0 && r < 8 {
                    let s = sq(f, r)
                    if context.isWall(s) { break }
                    if let piece = position.board[s] {
                        if piece.color == actor.opposite, piece.kind != .king, !context.isProtected(piece) {
                            var next = position
                            next.board[s] = nil
                            next.board[square] = nil
                            next.board[s] = queen
                            if kingSafe(actor, in: next) { second = s }
                        }
                        break
                    }
                    f += ray.dx; r += ray.dy
                }

                if let second {
                    action.chosenSquares = [queenSq, square]
                    action.origin = square
                    action.firstTarget = square
                    action.step = 2
                    action.validSquares = [second]
                    action.allowsFinish = finishAtFirst
                    action.prompt = finishAtFirst
                        ? "Tap a second target on the same line, or Finish to keep one capture."
                        : "Tap the second target on the same line."
                    pending = action
                } else if finishAtFirst {
                    let event = makeEvent(actor: actor, title: cardName,
                                          notation: "Royal Dominance · Q\(queenSq.squareName)–\(square.squareName) (1 capture)",
                                          cardID: action.cardID, squares: [queenSq, square])
                    completeCard(event, actor: actor)
                } else {
                    if let backup {
                        position = backup.position
                        capturedByWhite = backup.capturedByWhite
                        capturedByBlack = backup.capturedByBlack
                    }
                    backup = nil
                    throw PowerRuleError.noValidTarget("That capture cannot keep your king safe.")
                }
            } else if action.step == 2 {
                guard let first = action.origin, let queen = position.board[first],
                      let secondCaptured = targetableEnemy(at: square, actor: actor) else {
                    throw PowerRuleError.invalidTarget("That second target is not valid.")
                }
                guard kingSafe(actor, in: {
                    var next = position
                    next.board[first] = nil
                    next.board[square] = queen
                    return next
                }()) else {
                    throw PowerRuleError.invalidTarget("That second capture would leave your king in check.")
                }
                position.board[square] = nil
                addCaptured(secondCaptured, by: actor)
                position.board[first] = nil
                position.board[square] = queen
                position.halfmoveClock = 0
                position.clearLostCastlingRights()
                let path = [action.chosenSquares[0], action.chosenSquares[1], square]
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Royal Dominance · Q\(path.map(\.squareName).joined(separator: "–")) (2 captures)",
                                      cardID: action.cardID, squares: path)
                completeCard(event, actor: actor)
            }

        case "queen_chaos_move":
            if action.step == 0 {
                let dests = chaosDests(queenSq: square, actor: actor)
                guard !dests.isEmpty else {
                    throw PowerRuleError.noValidTarget("That queen has no safe chaos destination.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = dests
                action.prompt = "Choose any square, ignoring pieces."
                pending = action
            } else {
                guard action.step == 1, let origin = action.origin else {
                    throw PowerRuleError.invalidTarget("No queen selected.")
                }
                let move = Move(from: origin, to: square)
                let captured = position.applyUnchecked(move, advanceTurn: false)
                if let captured { addCaptured(captured, by: actor) }
                position.clearLostCastlingRights()
                let mark = captured == nil ? "" : "×"
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Chaos Move · Q\(origin.squareName)\(mark)\(square.squareName)",
                                      cardID: action.cardID, squares: [origin, square])
                completeCard(event, actor: actor)
            }

        // MARK: Bishop cards
        case "bishop_long_shot":
            guard let bishopSq = action.origin, let target = targetableEnemy(at: square, actor: actor) else {
                throw PowerRuleError.invalidTarget("That long-shot target is not valid.")
            }
            let diagonals = Set((0..<8).map { $0 * 9 } + (0..<8).map { 7 + $0 * 7 })
            guard diagonals.contains(square) else {
                throw PowerRuleError.invalidTarget("Long Shot only targets the two longest diagonals.")
            }
            saveBackup()
            position.board[square] = nil
            addCaptured(target, by: actor)
            position.halfmoveClock = 0
            position.clearLostCastlingRights()
            let event = makeEvent(actor: actor, title: cardName,
                                  notation: "Long Shot · \(target.kind.name) on \(square.squareName) captured",
                                  cardID: action.cardID, squares: [bishopSq, square])
            completeCard(event, actor: actor)

        case "bishop_portal":
            if action.step == 0 {
                let parity = (square.file + square.rank) % 2
                let dests = (0..<64).filter { d in
                    d != square && (d.file + d.rank) % 2 == parity && position.board[d] == nil && !context.isWall(d) &&
                    kingSafe(actor, in: {
                        var next = position
                        next.board[square] = nil
                        next.board[d] = position.board[square]
                        return next
                    }())
                }
                guard !dests.isEmpty else {
                    throw PowerRuleError.noValidTarget("That bishop has no safe empty square of its own colour.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = dests
                action.prompt = "Choose an empty square of the same colour."
                pending = action
            } else {
                guard action.step == 1, let origin = action.origin, let bishop = position.board[origin] else {
                    throw PowerRuleError.invalidTarget("The bishop is no longer available.")
                }
                var next = position
                next.board[origin] = nil
                next.board[square] = bishop
                guard kingSafe(actor, in: next) else {
                    throw PowerRuleError.invalidTarget("That portal would leave your king in check.")
                }
                position = next
                position.halfmoveClock += 1
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Bishop Portal · B\(origin.squareName)–\(square.squareName)",
                                      cardID: action.cardID, squares: [origin, square])
                completeCard(event, actor: actor)
            }

        case "bishop_diagonal_barrage":
            if action.step == 0 {
                let targets = barrageFirstTargets(bishopSq: square, actor: actor)
                guard !targets.isEmpty else {
                    throw PowerRuleError.noValidTarget("That bishop has no valid barrage target.")
                }
                action.step = 1
                action.origin = square
                action.chosenSquares = [square]
                action.validSquares = targets
                action.prompt = "Choose the first target on a diagonal."
                pending = action
            } else if action.step == 1 {
                guard let bishopSq = action.origin,
                      let candidates = barrageCandidates(bishopSq: bishopSq, actor: actor),
                      let rayIndex = candidates.first(where: { $0.value == square })?.key,
                      let firstCaptured = position.board[square] else {
                    throw PowerRuleError.invalidTarget("That first barrage target is not valid.")
                }
                saveBackup()
                position.board[square] = nil
                addCaptured(firstCaptured, by: actor)
                position.halfmoveClock = 0
                position.clearLostCastlingRights()
                let finishAtFirst = kingSafe(actor, in: position)

                // Second target must be the first piece on a different diagonal ray.
                var seconds: [Square] = []
                if let current = barrageCandidates(bishopSq: bishopSq, actor: actor) {
                    for (idx, target) in current where idx != rayIndex {
                        var next = position
                        next.board[target] = nil
                        if kingSafe(actor, in: next) { seconds.append(target) }
                    }
                }
                seconds.sort()

                if !seconds.isEmpty {
                    action.chosenSquares = [bishopSq, square]
                    action.origin = bishopSq
                    action.firstTarget = square
                    action.rayIndex = rayIndex
                    action.step = 2
                    action.validSquares = seconds
                    action.allowsFinish = finishAtFirst
                    action.prompt = finishAtFirst
                        ? "Tap a second target on a different diagonal, or Finish."
                        : "Tap the second target on a different diagonal."
                    pending = action
                } else if finishAtFirst {
                    let event = makeEvent(actor: actor, title: cardName,
                                          notation: "Diagonal Barrage · \(firstCaptured.kind.name) on \(square.squareName) captured",
                                          cardID: action.cardID, squares: [bishopSq, square])
                    completeCard(event, actor: actor)
                } else {
                    if let backup {
                        position = backup.position
                        capturedByWhite = backup.capturedByWhite
                        capturedByBlack = backup.capturedByBlack
                    }
                    backup = nil
                    throw PowerRuleError.noValidTarget("That capture cannot keep your king safe.")
                }
            } else if action.step == 2 {
                guard let bishopSq = action.origin, let first = action.firstTarget,
                      targetableEnemy(at: square, actor: actor) != nil else {
                    throw PowerRuleError.invalidTarget("That second barrage target is not valid.")
                }
                let secondCaptured = targetableEnemy(at: square, actor: actor)!
                position.board[square] = nil
                addCaptured(secondCaptured, by: actor)
                position.halfmoveClock = 0
                position.clearLostCastlingRights()
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Diagonal Barrage · 2 captures from B\(bishopSq.squareName)",
                                      cardID: action.cardID, squares: [bishopSq, first, square])
                completeCard(event, actor: actor)
            }

        case "bishop_color_control":
            guard let bishop = position.board[square], bishop.kind == .bishop, bishop.color == actor else {
                throw PowerRuleError.invalidTarget("Choose one of your bishops.")
            }
            let parity = (square.file + square.rank) % 2
            var ids: [Int] = []
            for i in 0..<64 {
                if let piece = position.board[i], piece.color == actor, (i.file + i.rank) % 2 == parity {
                    ids.append(piece.id)
                }
            }
            addEffect(kind: .colorControl, owner: actor, pieceIDs: ids, expiresAtTurn: completedTurns + 2)
            position.halfmoveClock += 1
            let side = parity == 0 ? "dark" : "light"
            let event = makeEvent(actor: actor, title: cardName,
                                  notation: "Color Control · \(side) squares shielded (\(ids.count) pieces)",
                                  cardID: action.cardID, squares: [square], parity: parity)
            completeCard(event, actor: actor)

        // MARK: Knight cards
        case "knight_knight_jump":
            if action.step == 0 {
                let dests = knightJumpDests(knightSq: square, actor: actor)
                guard !dests.isEmpty else {
                    throw PowerRuleError.noValidTarget("That knight has no safe jump destination.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = dests
                action.prompt = "Choose any square within three spaces."
                pending = action
            } else {
                guard action.step == 1, let origin = action.origin else {
                    throw PowerRuleError.invalidTarget("No knight selected.")
                }
                let move = Move(from: origin, to: square)
                var next = position
                let captured = next.applyUnchecked(move, advanceTurn: false)
                guard kingSafe(actor, in: next) else {
                    throw PowerRuleError.invalidTarget("That jump would leave your king in check.")
                }
                position = next
                if let captured { addCaptured(captured, by: actor) }
                position.clearLostCastlingRights()
                let mark = captured == nil ? "" : "×"
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Knight Jump · N\(origin.squareName)\(mark)\(square.squareName)",
                                      cardID: action.cardID, squares: [origin, square])
                completeCard(event, actor: actor)
            }

        case "knight_double_jump":
            if action.step == 0 {
                let firsts = doubleJumpFirstMoves(knightSq: square, actor: actor)
                guard !firsts.isEmpty else {
                    throw PowerRuleError.noValidTarget("That knight cannot make a second legal jump.")
                }
                action.step = 1
                action.origin = square
                action.chosenSquares = [square]
                action.validSquares = firsts.map(\.to)
                action.prompt = "Choose the knight's first jump."
                pending = action
            } else if action.step == 1 {
                guard let origin = action.origin else { throw PowerRuleError.invalidTarget("No knight selected.") }
                let firsts = doubleJumpFirstMoves(knightSq: origin, actor: actor)
                guard let move = firsts.first(where: { $0.to == square }) else {
                    throw PowerRuleError.invalidTarget("That first jump is not valid.")
                }
                saveBackup()
                let captured = position.applyUnchecked(move, advanceTurn: false)
                if let captured { addCaptured(captured, by: actor) }
                action.chosenSquares = [origin, square]
                action.origin = square
                action.step = 2
                action.validSquares = standardMoves(from: square, actor: actor).map(\.to)
                action.prompt = "Choose the knight's second jump. It may capture."
                pending = action
            } else if action.step == 2 {
                guard let knightSq = action.origin, action.chosenSquares.count >= 2 else {
                    throw PowerRuleError.invalidTarget("No knight is jumping.")
                }
                guard let move = standardMoves(from: knightSq, actor: actor).first(where: { $0.to == square }) else {
                    throw PowerRuleError.invalidTarget("That second jump is not valid.")
                }
                let captured = position.applyUnchecked(move, advanceTurn: false)
                if let captured { addCaptured(captured, by: actor) }
                let path = [action.chosenSquares[0], action.chosenSquares[1], square]
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Double Jump · N\(path.map(\.squareName).joined(separator: "–"))",
                                      cardID: action.cardID, squares: path)
                completeCard(event, actor: actor)
            }

        case "knight_fork":
            if action.step == 0 {
                let options = forkOptions(knightSq: square, actor: actor)
                guard !options.isEmpty else {
                    throw PowerRuleError.noValidTarget("That knight has no valid fork.")
                }
                action.step = 1
                action.origin = square
                action.chosenSquares = [square]
                action.validSquares = options.map(\.move.to)
                action.prompt = "Choose an enemy piece for the knight to capture."
                pending = action
            } else if action.step == 1 {
                guard let knightSq = action.origin,
                      let option = forkOptions(knightSq: knightSq, actor: actor).first(where: { $0.move.to == square }) else {
                    throw PowerRuleError.invalidTarget("That fork move is not valid.")
                }
                saveBackup()
                let captured = position.applyUnchecked(option.move, advanceTurn: false)
                if let captured { addCaptured(captured, by: actor) }
                action.chosenSquares = [knightSq, square]
                action.origin = square
                action.firstTarget = square
                action.step = 2
                action.validSquares = forkSecondTargets(knightAt: square, actor: actor)
                action.prompt = "Choose the second piece your knight forks."
                pending = action
            } else if action.step == 2 {
                guard let knightAt = action.origin, let firstCaptured = action.firstTarget,
                      let target = targetableEnemy(at: square, actor: actor) else {
                    throw PowerRuleError.invalidTarget("That fork target is not valid.")
                }
                saveBackup()
                position.board[square] = nil
                addCaptured(target, by: actor)
                position.halfmoveClock = 0
                position.clearLostCastlingRights()
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Fork · N\(knightAt.squareName) captures 2 (\(firstCaptured.squareName) & \(square.squareName))",
                                      cardID: action.cardID, squares: [action.chosenSquares[0], knightAt, square])
                completeCard(event, actor: actor)
            }

        case "knight_swap":
            if action.step == 0 {
                let targets = swapTargets(knightSq: square, actor: actor)
                guard !targets.isEmpty else {
                    throw PowerRuleError.noValidTarget("That knight has no safe swap partner.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = targets
                action.prompt = "Choose any non-king piece to swap places with."
                pending = action
            } else {
                guard action.step == 1, let knightSq = action.origin,
                      let knight = position.board[knightSq], let other = position.board[square],
                      other.kind != .king else {
                    throw PowerRuleError.invalidTarget("That swap is not valid.")
                }
                var next = position
                next.board[knightSq] = other
                next.board[square] = knight
                guard kingSafe(actor, in: next) && kingSafe(actor.opposite, in: next) else {
                    throw PowerRuleError.invalidTarget("That swap would leave a king in check.")
                }
                position = next
                position.clearLostCastlingRights()
                position.halfmoveClock += 1
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Knight Swap · N\(knightSq.squareName) ⇄ \(other.kind.name) \(square.squareName)",
                                      cardID: action.cardID, squares: [knightSq, square])
                completeCard(event, actor: actor)
            }

        // MARK: Pawn cards
        case "pawn_en_passant":
            if action.step == 0 {
                let moves = enPassantMoves(actor: actor).filter { $0.from == square }
                guard !moves.isEmpty else {
                    throw PowerRuleError.noValidTarget("That pawn has no en passant capture.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = moves.map(\.to)
                action.prompt = "Choose the en passant destination."
                pending = action
            } else {
                guard action.step == 1, let origin = action.origin,
                      let move = enPassantMoves(actor: actor).first(where: { $0.from == origin && $0.to == square }) else {
                    throw PowerRuleError.invalidTarget("That en passant capture is not valid.")
                }
                let captured = position.applyUnchecked(move, advanceTurn: false)
                if let captured { addCaptured(captured, by: actor) }
                let capturedSquare = square + (actor == .white ? -8 : 8)
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "En Passant · \(origin.squareName)×\(square.squareName)",
                                      cardID: action.cardID, squares: [origin, square, capturedSquare])
                completeCard(event, actor: actor)
            }

        case "pawn_promotion_boost":
            guard action.step == 0, let pawn = position.board[square], pawn.kind == .pawn, pawn.color == actor else {
                throw PowerRuleError.invalidTarget("Choose one of your pawns.")
            }
            let validKinds = Self.convertKinds.filter { kind in
                var next = position
                next.board[square] = Piece(color: actor, kind: kind, id: pawn.id)
                return kingSafe(actor, in: next)
            }
            guard !validKinds.isEmpty else {
                throw PowerRuleError.noValidTarget("That pawn cannot be promoted safely.")
            }
            action.step = 1
            action.origin = square
            action.validSquares = []
            action.options = validKinds.map(\.rawValue)
            action.optionLabels = validKinds.map(\.name)
            action.prompt = "Choose what the pawn becomes."
            pending = action

        case "pawn_pawn_rush":
            if action.step == 0 {
                guard let dest = rushTarget(pawnSq: square, actor: actor) else {
                    throw PowerRuleError.noValidTarget("That pawn cannot rush two squares safely.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = [dest]
                action.prompt = "Choose the square two spaces ahead."
                pending = action
            } else {
                guard action.step == 1, let origin = action.origin else {
                    throw PowerRuleError.invalidTarget("No pawn selected.")
                }
                let startRank = actor == .white ? 1 : 6
                let epAppropriate = origin.rank == startRank
                let move = Move(from: origin, to: square, isDoublePawn: true)
                var next = position
                _ = next.applyUnchecked(move, advanceTurn: false)
                guard kingSafe(actor, in: next) else {
                    throw PowerRuleError.invalidTarget("That rush would leave your king in check.")
                }
                if !epAppropriate { next.enPassant = nil }
                position = next
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Pawn Rush · \(origin.squareName)–\(square.squareName)",
                                      cardID: action.cardID, squares: [origin, square])
                completeCard(event, actor: actor)
            }

        case "pawn_sacrifice":
            if action.step == 0 {
                let targets = sacrificeTargets(pawnSq: square, actor: actor)
                guard !targets.isEmpty else {
                    throw PowerRuleError.noValidTarget("That pawn has no safe sacrifice target.")
                }
                action.step = 1
                action.origin = square
                action.validSquares = targets
                action.prompt = "Choose the enemy piece to remove with it."
                pending = action
            } else {
                guard action.step == 1, let pawnSq = action.origin,
                      let pawn = position.board[pawnSq], pawn.kind == .pawn, pawn.color == actor,
                      let target = targetableEnemy(at: square, actor: actor),
                      sacrificeTargets(pawnSq: pawnSq, actor: actor).contains(square) else {
                    throw PowerRuleError.invalidTarget("That sacrifice is not valid.")
                }
                position.board[pawnSq] = nil
                position.board[square] = nil
                addCaptured(target, by: actor)
                addCaptured(pawn, by: actor.opposite)
                position.halfmoveClock = 0
                position.clearLostCastlingRights()
                let event = makeEvent(actor: actor, title: cardName,
                                      notation: "Sacrifice · pawn and \(target.kind.name) on \(square.squareName) removed",
                                      cardID: action.cardID, squares: [pawnSq, square])
                completeCard(event, actor: actor)
            }

        default:
            throw PowerRuleError.invalidTarget("That card does not take a square target.")
        }
    }

    mutating func inputChoice(_ choice: String) throws {
        guard !status.isOver else { throw PowerRuleError.gameOver }
        guard var action = pending else { throw PowerRuleError.noCardInProgress }
        guard action.options.contains(choice) else { throw PowerRuleError.invalidChoice }
        let actor = action.actor
        let cardName = PowerCardCatalog.card(action.cardID)?.name ?? "Card"

        switch action.cardID {
        case "king_emergency_call":
            guard let kind = PieceKind(rawValue: choice),
                  let piece = capturedPieces(of: actor).first(where: { $0.kind == kind }) else {
                throw PowerRuleError.invalidChoice
            }
            let squares = emergencyPlacements(for: piece, actor: actor)
            guard !squares.isEmpty else {
                throw PowerRuleError.noValidTarget("That piece has no safe empty square on your half.")
            }
            action.step = 1
            action.selectedKind = choice
            action.validSquares = squares
            action.options = []
            action.optionLabels = []
            action.prompt = "Choose an empty square on your half of the board."
            pending = action

        case "pawn_promotion_boost":
            guard let square = action.origin, let pawn = position.board[square], pawn.kind == .pawn,
                  pawn.color == actor, let kind = PieceKind(rawValue: choice), Self.convertKinds.contains(kind) else {
                throw PowerRuleError.invalidTarget("That promotion is not valid.")
            }
            var next = position
            next.board[square] = Piece(color: actor, kind: kind, id: pawn.id)
            guard kingSafe(actor, in: next) else {
                throw PowerRuleError.invalidTarget("That promotion would leave your king in check.")
            }
            position = next
            position.halfmoveClock = 0
            let event = makeEvent(actor: actor, title: cardName,
                                  notation: "Promotion Boost · \(square.squareName) becomes a \(kind.name.lowercased())",
                                  cardID: action.cardID, squares: [square])
            completeCard(event, actor: actor)

        default:
            throw PowerRuleError.invalidChoice
        }
    }

    mutating func finishCard() throws {
        guard !status.isOver else { throw PowerRuleError.gameOver }
        guard let action = pending, action.allowsFinish else { throw PowerRuleError.cannotFinishNow }
        let actor = action.actor
        let cardName = PowerCardCatalog.card(action.cardID)?.name ?? "Card"
        switch action.cardID {
        case "queen_royal_dominance":
            guard action.step == 2, action.chosenSquares.count == 2, let first = action.firstTarget else {
                throw PowerRuleError.cannotFinishNow
            }
            let event = makeEvent(actor: actor, title: cardName,
                                  notation: "Royal Dominance · Q\(action.chosenSquares[0].squareName)–\(first.squareName) (1 capture)",
                                  cardID: action.cardID, squares: [action.chosenSquares[0], first])
            completeCard(event, actor: actor)
        case "bishop_diagonal_barrage":
            guard action.step == 2, let bishopSq = action.origin, let first = action.firstTarget else {
                throw PowerRuleError.cannotFinishNow
            }
            let event = makeEvent(actor: actor, title: cardName,
                                  notation: "Diagonal Barrage · 1 capture from B\(bishopSq.squareName)",
                                  cardID: action.cardID, squares: [bishopSq, first])
            completeCard(event, actor: actor)
        default:
            throw PowerRuleError.cannotFinishNow
        }
    }

    mutating func cancelCard() throws {
        guard pending != nil else { throw PowerRuleError.noCardInProgress }
        if let backup {
            position = backup.position
            capturedByWhite = backup.capturedByWhite
            capturedByBlack = backup.capturedByBlack
        }
        pending = nil
        backup = nil
    }

    // MARK: - Game endings

    mutating func resign(by color: ChessColor) {
        guard !status.isOver else { return }
        pending = nil
        backup = nil
        status = GameStatus(kind: .resigned, winner: color.opposite, reason: "resignation")
    }

    mutating func agreeDraw() {
        guard !status.isOver else { return }
        pending = nil
        backup = nil
        status = GameStatus(kind: .drawAgreed, winner: nil, reason: "agreement")
    }

    mutating func claimTimeout(loser: ChessColor) {
        guard !status.isOver else { return }
        pending = nil
        backup = nil
        status = GameStatus(kind: .timeout, winner: loser.opposite, reason: "timeout")
    }

    private mutating func clearLostCastlingRightsIfAny() {
        position.clearLostCastlingRights()
    }

    // MARK: - Card rule computations

    private func royalRetreatDestinations(actor: ChessColor, kingSq: Square) -> [Square] {
        guard let king = position.board[kingSq] else { return [] }
        let ctx = context
        return (0..<64).filter { dest in
            guard dest != kingSq, position.board[dest] == nil, !ctx.isWall(dest) else { return false }
            var next = position
            next.board[kingSq] = nil
            next.board[dest] = king
            return !ChessRules.isSquareAttacked(dest, by: actor.opposite, in: next, context: ctx)
        }
    }

    private func emergencyPlacements(for piece: Piece, actor: ChessColor) -> [Square] {
        let ranks: ClosedRange<Int> = actor == .white ? 0...3 : 4...7
        let ctx = context
        let revived = Piece(color: actor, kind: piece.kind, id: piece.id)
        return (0..<64).filter { dest in
            guard ranks.contains(dest.rank), position.board[dest] == nil, !ctx.isWall(dest) else { return false }
            var next = position
            next.board[dest] = revived
            return kingSafe(actor, in: next, context: ctx)
        }
    }

    private func lastStandMovers(actor: ChessColor) -> [Square] {
        guard let kingSq = ownSquares(actor, .king).first else { return [] }
        return lastStandMoversInternal(actor: actor, kingSq: kingSq)
    }

    private func lastStandMoversInternal(actor: ChessColor, kingSq: Square) -> [Square] {
        let checkers = ChessRules.slidingCheckers(of: kingSq, by: actor.opposite, in: position, context: context)
            .filter { !$0.between.isEmpty }
        guard !checkers.isEmpty else { return [] }
        let betweenSet = Set(checkers.flatMap(\.between))
        return (0..<64).filter { from in
            guard let piece = position.board[from], piece.color == actor, piece.kind != .king, !context.isWall(from) else {
                return false
            }
            return betweenSet.contains { dest in
                guard dest != from, position.board[dest] == nil, !context.isWall(dest) else { return false }
                var next = position
                next.board[from] = nil
                next.board[dest] = piece
                return kingSafe(actor, in: next)
            }
        }
    }

    private func lastStandDests(from: Square, actor: ChessColor) -> [Square] {
        guard let kingSq = ownSquares(actor, .king).first, let piece = position.board[from],
              piece.color == actor, piece.kind != .king else { return [] }
        let checkers = ChessRules.slidingCheckers(of: kingSq, by: actor.opposite, in: position, context: context)
            .filter { !$0.between.isEmpty }
        let candidates = Array(Set(checkers.flatMap(\.between))).sorted()
        return candidates.filter { dest in
            guard dest != from, position.board[dest] == nil, !context.isWall(dest) else { return false }
            var next = position
            next.board[from] = nil
            next.board[dest] = piece
            return kingSafe(actor, in: next)
        }
    }

    private func sprintFirstMoves(rookSq: Square, actor: ChessColor) -> [Move] {
        let firsts = standardMoves(from: rookSq, actor: actor)
        return firsts.filter { move in
            let child = afterMove(move, from: position)
            return !standardMoves(from: move.to, actor: actor, in: child).isEmpty
        }
    }

    private func wallSegments(actor: ChessColor) -> [WallSegment] {
        let ctx = context
        var segments: [WallSegment] = []
        let dirs = [(1, 0), (0, 1), (1, 1), (1, -1)]
        for start in 0..<64 {
            guard position.board[start] == nil, !ctx.isWall(start) else { continue }
            // One-square wall.
            if kingSafe(actor, in: position, context: {
                var c = ctx
                c.walls.insert(start)
                return c
            }()) {
                segments.append(WallSegment(start: start, end: start, squares: [start]))
            }
            for (dx, dy) in dirs {
                var squares: [Square] = [start]
                for length in 2...3 {
                    let f = start.file + dx * (length - 1)
                    let r = start.rank + dy * (length - 1)
                    guard f >= 0 && f < 8 && r >= 0 && r < 8 else { break }
                    let s = sq(f, r)
                    guard position.board[s] == nil, !ctx.isWall(s) else { break }
                    squares.append(s)
                    let end = squares.last!
                    var candidateCtx = ctx
                    candidateCtx.walls.formUnion(squares)
                    if kingSafe(actor, in: position, context: candidateCtx) {
                        segments.append(WallSegment(start: start, end: end, squares: squares))
                    }
                }
            }
        }
        return segments
    }

    private func wallBetween(_ a: Square, _ b: Square) -> Bool {
        let walls = context.walls
        guard !walls.isEmpty else { return false }
        let df = b.file - a.file
        let dr = b.rank - a.rank
        guard df == 0 || dr == 0 || abs(df) == abs(dr) else { return false }
        let steps = max(abs(df), abs(dr))
        guard steps > 1 else { return false }
        let dx = df == 0 ? 0 : (df > 0 ? 1 : -1)
        let dy = dr == 0 ? 0 : (dr > 0 ? 1 : -1)
        for k in 1..<steps {
            let s = sq(a.file + dx * k, a.rank + dy * k)
            if walls.contains(s) { return true }
        }
        return false
    }

    private func cannonTargets(rookSq: Square, actor: ChessColor) -> [Square] {
        (0..<64).filter { target in
            guard target != rookSq else { return false }
            guard target.file == rookSq.file || target.rank == rookSq.rank else { return false }
            guard targetableEnemy(at: target, actor: actor) != nil else { return false }
            guard !wallBetween(rookSq, target) else { return false }
            var next = position
            next.board[target] = nil
            return kingSafe(actor, in: next)
        }
    }

    private func teleportDests(rookSq: Square, actor: ChessColor) -> [Square] {
        guard let rook = position.board[rookSq], rook.kind == .rook, rook.color == actor else { return [] }
        let walls = context.walls
        return (0..<64).filter { dest in
            guard dest != rookSq, position.board[dest] == nil, !walls.contains(dest) else { return false }
            var next = position
            next.board[rookSq] = nil
            next.board[dest] = rook
            return kingSafe(actor, in: next)
        }
    }

    private func gambitDests(queenSq: Square, actor: ChessColor) -> [Square] {
        guard let queen = position.board[queenSq], queen.kind == .queen, queen.color == actor else { return [] }
        let ctx = context
        let walls = ctx.walls
        return ChessRules.knightOffsets.compactMap { dx, dy in
            let f = queenSq.file + dx, r = queenSq.rank + dy
            guard f >= 0 && f < 8 && r >= 0 && r < 8 else { return nil }
            let dest = sq(f, r)
            guard !walls.contains(dest) else { return nil }
            if let targetPiece = position.board[dest] {
                guard targetPiece.color != actor, targetPiece.kind != .king, !ctx.isProtected(targetPiece) else { return nil }
            }
            let child = afterMove(Move(from: queenSq, to: dest), from: position)
            return kingSafe(actor, in: child) ? dest : nil
        }
    }

    private func dominanceRays(queenSq: Square, actor: ChessColor) -> [DominanceRay] {
        guard let queen = position.board[queenSq], queen.kind == .queen, queen.color == actor else { return [] }
        let ctx = context
        var result: [DominanceRay] = []
        for (dx, dy) in ChessRules.allDirections {
            var first: Square? = nil
            var f = queenSq.file + dx, r = queenSq.rank + dy
            while f >= 0 && f < 8 && r >= 0 && r < 8 {
                let s = sq(f, r)
                if ctx.isWall(s) { break }
                if let piece = position.board[s] {
                    if piece.color == actor.opposite, piece.kind != .king, !ctx.isProtected(piece) {
                        first = s
                    }
                    break
                }
                f += dx; r += dy
            }
            guard let firstSquare = first else { continue }

            // Finish after capturing only the first piece.
            var firstNext = position
            firstNext.board[firstSquare] = nil
            firstNext.board[queenSq] = nil
            firstNext.board[firstSquare] = queen
            let finishFirst = kingSafe(actor, in: firstNext, context: ctx)

            // Find a second capturable piece directly beyond the first along the ray.
            var second: Square? = nil
            var f2 = firstSquare.file + dx, r2 = firstSquare.rank + dy
            while f2 >= 0 && f2 < 8 && r2 >= 0 && r2 < 8 {
                let s = sq(f2, r2)
                if ctx.isWall(s) { break }
                if let piece = position.board[s] {
                    if piece.color == actor.opposite, piece.kind != .king, !ctx.isProtected(piece) {
                        second = s
                    }
                    break
                }
                f2 += dx; r2 += dy
            }
            var finishSecond = false
            if let second {
                var secondNext = position
                secondNext.board[firstSquare] = nil
                secondNext.board[second] = nil
                secondNext.board[queenSq] = nil
                secondNext.board[second] = queen
                finishSecond = kingSafe(actor, in: secondNext, context: ctx)
            }
            if finishFirst || finishSecond {
                result.append(DominanceRay(dx: dx, dy: dy, first: firstSquare, second: second,
                                           finishAtFirstSafe: finishFirst, finishAtSecondSafe: finishSecond))
            }
        }
        return result
    }

    private func chaosDests(queenSq: Square, actor: ChessColor) -> [Square] {
        guard let queen = position.board[queenSq], queen.kind == .queen, queen.color == actor else { return [] }
        let ctx = context
        return (0..<64).compactMap { dest in
            guard dest != queenSq, !ctx.isWall(dest) else { return nil }
            if let targetPiece = position.board[dest] {
                guard targetPiece.color != actor, targetPiece.kind != .king, !ctx.isProtected(targetPiece) else { return nil }
            }
            let child = afterMove(Move(from: queenSq, to: dest), from: position)
            return kingSafe(actor, in: child, context: ctx) ? dest : nil
        }
    }

    private func portalDests(bishopSq: Square, actor: ChessColor) -> [Square] {
        guard let bishop = position.board[bishopSq], bishop.kind == .bishop, bishop.color == actor else { return [] }
        let ctx = context
        let parity = (bishopSq.file + bishopSq.rank) % 2
        return (0..<64).filter { dest in
            guard dest != bishopSq, (dest.file + dest.rank) % 2 == parity,
                  position.board[dest] == nil, !ctx.isWall(dest) else { return false }
            var next = position
            next.board[bishopSq] = nil
            next.board[dest] = bishop
            return kingSafe(actor, in: next, context: ctx)
        }
    }

    /// For each diagonal ray from the bishop, the first piece on that ray if it is
    /// a capturable enemy non-king piece. Walls and other pieces block the ray.
    private func barrageCandidates(bishopSq: Square, actor: ChessColor) -> [Int: Square]? {
        guard let bishop = position.board[bishopSq], bishop.kind == .bishop, bishop.color == actor else { return nil }
        let ctx = context
        var result: [Int: Square] = [:]
        for (index, dir) in Self.diagonalDirs.enumerated() {
            var f = bishopSq.file + dir.0, r = bishopSq.rank + dir.1
            while f >= 0 && f < 8 && r >= 0 && r < 8 {
                let s = sq(f, r)
                if ctx.isWall(s) { break }
                if let piece = position.board[s] {
                    if piece.color == actor.opposite, piece.kind != .king, !ctx.isProtected(piece) {
                        result[index] = s
                    }
                    break
                }
                f += dir.0; r += dir.1
            }
        }
        return result
    }

    private func barrageFirstTargets(bishopSq: Square, actor: ChessColor) -> [Square] {
        guard let candidates = barrageCandidates(bishopSq: bishopSq, actor: actor) else { return [] }
        var valid: Set<Square> = []
        for (ray, target) in candidates {
            var next = position
            next.board[target] = nil
            if kingSafe(actor, in: next) {
                valid.insert(target)
            } else {
                // A second capture on another ray may remove the checking piece.
                for (otherRay, second) in candidates where otherRay != ray {
                    var pair = next
                    pair.board[second] = nil
                    if kingSafe(actor, in: pair) { valid.insert(target) }
                }
            }
        }
        return valid.sorted()
    }

    private func knightJumpDests(knightSq: Square, actor: ChessColor) -> [Square] {
        guard let knight = position.board[knightSq], knight.kind == .knight, knight.color == actor else { return [] }
        let ctx = context
        return (0..<64).compactMap { dest in
            guard dest != knightSq else { return nil }
            let df = abs(dest.file - knightSq.file), dr = abs(dest.rank - knightSq.rank)
            guard max(df, dr) >= 1, max(df, dr) <= 3 else { return nil }
            guard !ctx.isWall(dest) else { return nil }
            if let targetPiece = position.board[dest] {
                guard targetPiece.color != actor, targetPiece.kind != .king, !ctx.isProtected(targetPiece) else { return nil }
            }
            let child = afterMove(Move(from: knightSq, to: dest), from: position)
            return kingSafe(actor, in: child, context: ctx) ? dest : nil
        }
    }

    private func doubleJumpFirstMoves(knightSq: Square, actor: ChessColor) -> [Move] {
        let firsts = standardMoves(from: knightSq, actor: actor)
        return firsts.filter { move in
            let child = afterMove(move, from: position)
            return !standardMoves(from: move.to, actor: actor, in: child).isEmpty
        }
    }

    private func forkSecondTargets(knightAt: Square, actor: ChessColor) -> [Square] {
        let ctx = context
        return ChessRules.knightOffsets.compactMap { dx, dy in
            let f = knightAt.file + dx, r = knightAt.rank + dy
            guard f >= 0 && f < 8 && r >= 0 && r < 8 else { return nil }
            let dest = sq(f, r)
            guard targetableEnemy(at: dest, actor: actor, context: ctx) != nil else { return nil }
            var next = position
            next.board[dest] = nil
            return kingSafe(actor, in: next, context: ctx) ? dest : nil
        }.sorted()
    }

    private func forkOptions(knightSq: Square, actor: ChessColor) -> [ForkOption] {
        guard let knight = position.board[knightSq], knight.kind == .knight, knight.color == actor else { return [] }
        let captures = standardMoves(from: knightSq, actor: actor).filter { move in
            position.board[move.to] != nil && move.promotion == nil
        }
        var result: [ForkOption] = []
        for move in captures {
            let child = afterMove(move, from: position)
            // Temporarily evaluate second targets on the child position.
            let targets = forkSecondTargetsIn(child, knightAt: move.to, actor: actor)
            if !targets.isEmpty {
                result.append(ForkOption(move: move, secondTargets: targets))
            }
        }
        return result
    }

    private func forkSecondTargetsIn(_ pos: ChessPosition, knightAt: Square, actor: ChessColor) -> [Square] {
        let ctx = context
        return ChessRules.knightOffsets.compactMap { dx, dy in
            let f = knightAt.file + dx, r = knightAt.rank + dy
            guard f >= 0 && f < 8 && r >= 0 && r < 8 else { return nil }
            let dest = sq(f, r)
            guard let piece = pos.board[dest], piece.color == actor.opposite, piece.kind != .king,
                  !ctx.isProtected(piece) else { return nil }
            var next = pos
            next.board[dest] = nil
            return kingSafe(actor, in: next, context: ctx) ? dest : nil
        }.sorted()
    }

    private func swapTargets(knightSq: Square, actor: ChessColor) -> [Square] {
        guard let knight = position.board[knightSq], knight.kind == .knight, knight.color == actor else { return [] }
        let ctx = context
        return (0..<64).filter { targetSq in
            guard targetSq != knightSq, let other = position.board[targetSq], other.kind != .king else { return false }
            var next = position
            next.board[knightSq] = other
            next.board[targetSq] = knight
            return kingSafe(actor, in: next, context: ctx) && kingSafe(actor.opposite, in: next, context: ctx)
        }
    }

    private func enPassantMoves(actor: ChessColor) -> [Move] {
        ChessRules.legalMoves(in: position, for: actor, context: context).filter { $0.isEnPassant }
    }

    private func rushTarget(pawnSq: Square, actor: ChessColor) -> Square? {
        guard let pawn = position.board[pawnSq], pawn.kind == .pawn, pawn.color == actor else { return nil }
        let ctx = context
        let dir = actor == .white ? 1 : -1
        let midRank = pawnSq.rank + dir
        let destRank = pawnSq.rank + dir * 2
        let promoRank = actor == .white ? 7 : 0
        guard midRank >= 0 && midRank < 8, destRank >= 0 && destRank < 8, destRank != promoRank else { return nil }
        let mid = sq(pawnSq.file, midRank)
        let dest = sq(pawnSq.file, destRank)
        guard position.board[mid] == nil, position.board[dest] == nil,
              !ctx.isWall(mid), !ctx.isWall(dest) else { return nil }
        let move = Move(from: pawnSq, to: dest, isDoublePawn: true)
        let child = afterMove(move, from: position)
        return kingSafe(actor, in: child, context: ctx) ? dest : nil
    }

    private func sacrificeTargets(pawnSq: Square, actor: ChessColor) -> [Square] {
        guard let pawn = position.board[pawnSq], pawn.kind == .pawn, pawn.color == actor else { return [] }
        let ctx = context
        return (0..<64).filter { targetSq in
            guard targetableEnemy(at: targetSq, actor: actor, context: ctx) != nil else { return false }
            var next = position
            next.board[pawnSq] = nil
            next.board[targetSq] = nil
            return kingSafe(actor, in: next, context: ctx)
        }
    }
}

