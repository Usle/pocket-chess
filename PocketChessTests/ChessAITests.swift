import XCTest
@testable import PocketChess

final class ChessAITests: XCTestCase {

    func testEveryLevelReturnsALegalMoveFromStart() {
        for level in AIDifficulty.allCases {
            let game = ChessGame()
            let outcome = ChessAI.bestMove(in: game, difficulty: level, timeLimitOverride: 0.35, seed: 42)
            XCTAssertNotNil(outcome, "Level \(level.title) returned no move")
            XCTAssertTrue(game.legalMoves.contains(outcome!.move), "Level \(level.title) returned an illegal move")
            XCTAssertGreaterThanOrEqual(outcome!.depth, 1)
            XCTAssertGreaterThan(outcome!.nodes, 0)
        }
    }

    func testEveryLevelHandlesCheckEvasion() {
        let game = ChessGame(fen: "k3r3/8/8/8/8/R7/8/4K3 w - - 0 1")
        for level in AIDifficulty.allCases {
            let outcome = ChessAI.bestMove(in: game, difficulty: level, timeLimitOverride: 0.3, seed: 7)
            XCTAssertNotNil(outcome)
            var next = game.position
            _ = next.applyUnchecked(outcome!.move, advanceTurn: true)
            XCTAssertFalse(ChessRules.isInCheck(.white, in: next), "\(level.title) failed to evade check")
        }
    }

    func testAIPlaysBothColors() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3)))
        let blackOutcome = ChessAI.bestMove(in: game, difficulty: .casual, timeLimitOverride: 0.4, seed: 11)
        XCTAssertNotNil(blackOutcome)
        XCTAssertTrue(game.legalMoves.contains(blackOutcome!.move))
        XCTAssertNotNil(game.make(move: blackOutcome!.move))
        let whiteOutcome = ChessAI.bestMove(in: game, difficulty: .casual, timeLimitOverride: 0.4, seed: 12)
        XCTAssertNotNil(whiteOutcome)
        XCTAssertTrue(game.legalMoves.contains(whiteOutcome!.move))
    }

    func testBeginnerCanMakeAMistakeButStillPlaysLegalMoves() {
        let game = ChessGame()
        var uniqueMoves: Set<Move> = []
        for seed in 1...20 as ClosedRange<UInt64> {
            let outcome = ChessAI.bestMove(in: game, difficulty: .beginner, timeLimitOverride: 0.25, seed: seed)
            XCTAssertNotNil(outcome)
            XCTAssertTrue(game.legalMoves.contains(outcome!.move))
            uniqueMoves.insert(outcome!.move)
        }
        XCTAssertGreaterThan(uniqueMoves.count, 1, "Beginner should not always play the identical move")
    }

    func testIntermediateTakesAnUndefendedQueen() {
        let game = ChessGame(fen: "4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1")
        let outcome = ChessAI.bestMove(in: game, difficulty: .intermediate, timeLimitOverride: 1.5, seed: 3)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome!.move.from, sq(3, 0))
        XCTAssertEqual(outcome!.move.to, sq(3, 4))
    }

    func testAdvancedFindsMateInOne() {
        let game = ChessGame(fen: "6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1")
        let outcome = ChessAI.bestMove(in: game, difficulty: .advanced, timeLimitOverride: 2.5, seed: 5)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome!.move.from, sq(0, 0))
        XCTAssertEqual(outcome!.move.to, sq(0, 7))
        XCTAssertGreaterThan(outcome!.score, 90_000)
    }

    func testAIPromotesAPawn() {
        let game = ChessGame(fen: "4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
        let outcome = ChessAI.bestMove(in: game, difficulty: .intermediate, timeLimitOverride: 1.5, seed: 9)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome!.move.from, sq(0, 6))
        XCTAssertEqual(outcome!.move.to, sq(0, 7))
        XCTAssertEqual(outcome!.move.promotion, .queen)
    }

    func testExpertHasDeeperSearchThanBeginner() {
        let expert = ChessAI.config(for: .expert)
        let advanced = ChessAI.config(for: .advanced)
        let intermediate = ChessAI.config(for: .intermediate)
        let casual = ChessAI.config(for: .casual)
        let beginner = ChessAI.config(for: .beginner)
        XCTAssertGreaterThan(expert.maxDepth, advanced.maxDepth)
        XCTAssertGreaterThan(advanced.maxDepth, intermediate.maxDepth)
        XCTAssertGreaterThan(intermediate.maxDepth, casual.maxDepth)
        XCTAssertGreaterThan(casual.maxDepth, beginner.maxDepth)
        XCTAssertEqual(beginner.maxDepth, 1)
        XCTAssertEqual(expert.maxDepth, 5)
        XCTAssertFalse(beginner.useQuiescence)
        XCTAssertTrue(expert.useQuiescence)
    }

    func testEvaluationRewardsMaterialAndCenter() {
        let start = ChessGame().position
        let upAQueen = ChessPosition(fen: "4k3/8/8/8/8/8/8/3QK3 w - - 0 1")
        XCTAssertGreaterThan(ChessAI.evaluate(upAQueen), ChessAI.evaluate(start))
        let centerKnight = ChessPosition(fen: "4k3/8/8/8/3N4/8/8/4K3 w - - 0 1")
        let cornerKnight = ChessPosition(fen: "4k3/8/8/8/8/8/8/N3K3 w - - 0 1")
        XCTAssertGreaterThan(ChessAI.evaluate(centerKnight), ChessAI.evaluate(cornerKnight))
        let whiteQueen = ChessPosition(fen: "4k3/8/8/8/8/8/8/4K2Q w - - 0 1")
        let blackQueen = ChessPosition(fen: "4k2q/8/8/8/8/8/8/4K3 w - - 0 1")
        XCTAssertGreaterThan(ChessAI.evaluate(whiteQueen), 0)
        XCTAssertLessThan(ChessAI.evaluate(blackQueen), 0)
    }
}
