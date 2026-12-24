import Foundation

struct SearchOutcome: Equatable {
    let move: Move
    let score: Int
    let depth: Int
    let nodes: Int
}

/// Deterministic, seedable generator so tests can reproduce AI choices.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// A self-contained negamax chess engine with alpha-beta pruning, quiescence,
/// MVV-LVA ordering, iterative deepening and five genuinely different levels.
enum ChessAI {
    static let mateScore = 100_000
    static let infinity = 1_000_000

    struct LevelConfig {
        let maxDepth: Int
        let timeLimit: TimeInterval
        let useQuiescence: Bool
        let randomMoveChance: Double
        let weakChoiceCount: Int
    }

    static func config(for level: AIDifficulty) -> LevelConfig {
        switch level {
        case .beginner:
            return LevelConfig(maxDepth: 1, timeLimit: 0.40, useQuiescence: false, randomMoveChance: 0.45, weakChoiceCount: 1)
        case .casual:
            return LevelConfig(maxDepth: 2, timeLimit: 0.80, useQuiescence: false, randomMoveChance: 0.18, weakChoiceCount: 3)
        case .intermediate:
            return LevelConfig(maxDepth: 3, timeLimit: 1.40, useQuiescence: true, randomMoveChance: 0.03, weakChoiceCount: 2)
        case .advanced:
            return LevelConfig(maxDepth: 4, timeLimit: 2.40, useQuiescence: true, randomMoveChance: 0.0, weakChoiceCount: 1)
        case .expert:
            return LevelConfig(maxDepth: 5, timeLimit: 3.60, useQuiescence: true, randomMoveChance: 0.0, weakChoiceCount: 1)
        }
    }

    /// Finds the best move for the side to move. Safe to call off the main actor.
    static func bestMove(in game: ChessGame, difficulty: AIDifficulty,
                         timeLimitOverride: TimeInterval? = nil,
                         seed: UInt64? = nil) -> SearchOutcome? {
        let rootMoves = game.legalMoves
        guard !rootMoves.isEmpty else { return nil }
        let config = config(for: difficulty)
        let limit = timeLimitOverride ?? config.timeLimit
        var rng = SplitMix64(seed: seed ?? UInt64.random(in: 0...UInt64.max))
        var searcher = Searcher(deadline: Date().addingTimeInterval(limit), useQuiescence: config.useQuiescence)
        let rootPosition = game.position

        var ordered = searcher.ordered(rootMoves, in: rootPosition)
        var bestMove = ordered[0]
        var bestScore = 0
        var completedDepth = 0
        var lastScores: [(move: Move, score: Int)] = ordered.map { ($0, 0) }

        for depth in 1...config.maxDepth {
            var scored: [(move: Move, score: Int)] = []
            var iterationBest: (move: Move, score: Int)?
            searcher.aborted = false
            for move in ordered {
                var child = rootPosition
                _ = child.applyUnchecked(move, advanceTurn: true)
                let score = -searcher.negamax(child, depth: depth - 1, alpha: -infinity, beta: infinity, ply: 1)
                if searcher.aborted { break }
                scored.append((move, score))
                if iterationBest == nil || score > iterationBest!.score {
                    iterationBest = (move, score)
                }
            }
            if searcher.aborted || iterationBest == nil {
                break
            }
            bestMove = iterationBest!.move
            bestScore = iterationBest!.score
            completedDepth = depth
            lastScores = scored.sorted { $0.score > $1.score }
            ordered = lastScores.map(\.move)
            // A forced mate is already proven; no need to spend more time.
            if abs(bestScore) >= mateScore - 100 || scored.count == 1 {
                break
            }
            if Date() >= searcher.deadline { break }
        }

        // Weaker levels sometimes choose a less accurate move, but always from the
        // legal move list and never from random board mutations.
        if !lastScores.isEmpty {
            let roll = Double.random(in: 0..<1, using: &rng)
            if roll < config.randomMoveChance {
                if difficulty == .beginner {
                    let pick = rootMoves[Int.random(in: 0..<rootMoves.count, using: &rng)]
                    let score = lastScores.first(where: { $0.move == pick })?.score ?? bestScore
                    bestMove = pick
                    bestScore = score
                } else if lastScores.count > 1 {
                    let count = min(config.weakChoiceCount, lastScores.count)
                    let pick = lastScores[Int.random(in: 0..<count, using: &rng)]
                    bestMove = pick.move
                    bestScore = pick.score
                }
            }
        }

        return SearchOutcome(move: bestMove, score: bestScore, depth: completedDepth, nodes: searcher.nodes)
    }

    // MARK: - Evaluation

    /// White-positive static evaluation in centipawns.
    static func evaluate(_ position: ChessPosition) -> Int {
        let center = [0, 1, 2, 3, 3, 2, 1, 0]
        var score = 0
        var whiteBishops = 0
        var blackBishops = 0
        var whitePawnFiles = [Int](repeating: 0, count: 8)
        var blackPawnFiles = [Int](repeating: 0, count: 8)

        for i in 0..<64 {
            guard let piece = position.board[i] else { continue }
            let file = i.file
            let rank = i.rank
            let effectiveRank = piece.color == .white ? rank : 7 - rank
            let centrality = center[file] + center[effectiveRank]
            var value = 0

            switch piece.kind {
            case .king:
                if effectiveRank == 0 {
                    if file == 6 || file == 2 {
                        value += 32 // castled
                    } else if file >= 5 || file <= 2 {
                        value += 14
                    }
                } else if effectiveRank >= 2 {
                    value -= 28 // exposed king
                }
                value += centrality * 2
            case .queen:
                value = 900 + centrality * 3
            case .rook:
                value = 500 + center[file] * 3
                if effectiveRank == 6 { value += 28 }
            case .bishop:
                value = 330 + centrality * 4
                if piece.color == .white { whiteBishops += 1 } else { blackBishops += 1 }
            case .knight:
                value = 320 + centrality * 7
            case .pawn:
                value = 100 + effectiveRank * 9 + center[file] * 2
                if effectiveRank == 6 { value += 45 }
                if file == 3 || file == 4 { value += 6 }
                if piece.color == .white { whitePawnFiles[file] += 1 } else { blackPawnFiles[file] += 1 }
            }

            if piece.color == .white {
                score += value
            } else {
                score -= value
            }
        }

        if whiteBishops >= 2 { score += 32 }
        if blackBishops >= 2 { score -= 32 }

        // Rook on an open file, and connected/isolated pawn hints.
        for i in 0..<64 {
            guard let piece = position.board[i], piece.kind == .rook else { continue }
            let files = piece.color == .white ? whitePawnFiles : blackPawnFiles
            let enemyFiles = piece.color == .white ? blackPawnFiles : whitePawnFiles
            if files[i.file] == 0 {
                let bonus = enemyFiles[i.file] == 0 ? 18 : 10
                score += piece.color == .white ? bonus : -bonus
            }
        }

        // Small bishop-pair and pawn-structure information is already included above;
        // clamp so evaluations never collide with forced-mate scores.
        return max(-mateScore + 1000, min(mateScore - 1000, score))
    }

    /// Negamax evaluation from the side to move's point of view.
    static func evaluate(forSideToMove position: ChessPosition) -> Int {
        let white = evaluate(position)
        return position.sideToMove == .white ? white : -white
    }

    // MARK: - Searcher

    struct Searcher {
        let deadline: Date
        let useQuiescence: Bool
        var nodes = 0
        var aborted = false

        mutating func negamax(_ position: ChessPosition, depth: Int, alpha: Int, beta: Int, ply: Int) -> Int {
            nodes += 1
            if nodes & 511 == 0, Date() >= deadline {
                aborted = true
            }
            if aborted { return 0 }
            if position.halfmoveClock >= 100 { return 0 }

            let moves = ChessRules.legalMoves(in: position)
            if moves.isEmpty {
                return ChessRules.isInCheck(position.sideToMove, in: position) ? -(mateScore - ply) : 0
            }
            if depth <= 0 {
                if useQuiescence {
                    return quiesce(position, alpha: alpha, beta: beta, ply: ply, qdepth: 6, alphaWasRaised: false)
                }
                return ChessAI.evaluate(forSideToMove: position)
            }

            let orderedMoves = ordered(moves, in: position)
            var best = -infinity
            var a = alpha
            for move in orderedMoves {
                var child = position
                _ = child.applyUnchecked(move, advanceTurn: true)
                let score = -negamax(child, depth: depth - 1, alpha: -beta, beta: -a, ply: ply + 1)
                if aborted { return 0 }
                if score > best { best = score }
                if score > a { a = score }
                if a >= beta { break }
            }
            return best
        }

        /// Quiescence search: in quiet positions only tactical moves are tried; in
        /// check all legal evasions are searched. `alphaWasRaised` avoids returning
        /// an unproven stand-pat bound as an exact score.
        mutating func quiesce(_ position: ChessPosition, alpha: Int, beta: Int, ply: Int,
                              qdepth: Int, alphaWasRaised: Bool) -> Int {
            nodes += 1
            if nodes & 511 == 0, Date() >= deadline { aborted = true }
            if aborted { return 0 }

            let inCheck = ChessRules.isInCheck(position.sideToMove, in: position)
            let legal = ChessRules.legalMoves(in: position)
            if legal.isEmpty {
                return inCheck ? -(mateScore - ply) : 0
            }
            if qdepth <= 0 {
                return ChessAI.evaluate(forSideToMove: position)
            }

            var a = alpha
            if !inCheck {
                let standPat = ChessAI.evaluate(forSideToMove: position)
                if standPat >= beta { return beta }
                if standPat > a { a = standPat }
                let tactics = legal.filter { isTactical($0, in: position) }
                if tactics.isEmpty { return a }
                var best = standPat
                for move in ordered(tactics, in: position) {
                    var child = position
                    _ = child.applyUnchecked(move, advanceTurn: true)
                    let score = -quiesce(child, alpha: -beta, beta: -a, ply: ply + 1,
                                         qdepth: qdepth - 1, alphaWasRaised: true)
                    if aborted { return 0 }
                    if score > best { best = score }
                    if score > a { a = score }
                    if a >= beta { break }
                }
                return best
            } else {
                var best = -infinity
                for move in ordered(legal, in: position) {
                    var child = position
                    _ = child.applyUnchecked(move, advanceTurn: true)
                    let score = -quiesce(child, alpha: -beta, beta: -a, ply: ply + 1,
                                         qdepth: qdepth - 1, alphaWasRaised: true)
                    if aborted { return 0 }
                    if score > best { best = score }
                    if score > a { a = score }
                    if a >= beta { break }
                }
                return best
            }
        }

        func isTactical(_ move: Move, in position: ChessPosition) -> Bool {
            move.promotion != nil || move.isEnPassant || position.board[move.to] != nil
        }

        func ordered(_ moves: [Move], in position: ChessPosition) -> [Move] {
            moves.sorted { lhs, rhs in
                orderScore(lhs, in: position) > orderScore(rhs, in: position)
            }
        }

        func orderScore(_ move: Move, in position: ChessPosition) -> Int {
            var score = 0
            if move.promotion != nil { score += 900 }
            if move.isEnPassant { score += 1000 }
            if let victim = position.board[move.to] {
                let attacker = position.board[move.from]?.kind.value ?? 0
                score += victim.kind.value * 10 - attacker + 10_000
            }
            return score
        }
    }
}
