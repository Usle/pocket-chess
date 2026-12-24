import XCTest
import UIKit
@testable import PocketChess

// MARK: - Helpers

private func card(_ id: String) -> PowerCard {
    guard let card = PowerCardCatalog.card(id) else {
        fatalError("Missing card \(id)")
    }
    return card
}

private func newGame(_ fen: String, white: [String] = [], black: [String] = []) -> PowerChessGame {
    PowerChessGame(whiteDeck: white, blackDeck: black, fen: fen)
}

private func assertRuleError(_ expected: PowerRuleError, file: StaticString = #filePath, line: UInt = #line,
                             _ body: () throws -> Void) {
    XCTAssertThrowsError(try body(), file: file, line: line) { error in
        XCTAssertEqual(error as? PowerRuleError, expected, file: file, line: line)
    }
}

// MARK: - Catalog and decks

final class PowerCardCatalogTests: XCTestCase {
    func testCatalogHasAll24UniqueCardsFromReference() {
        let all = PowerCardCatalog.all
        XCTAssertEqual(all.count, 24)
        XCTAssertEqual(Set(all.map(\.id)).count, 24)
        XCTAssertEqual(all.filter { $0.category == .king }.count, 4)
        XCTAssertEqual(all.filter { $0.category == .rook }.count, 4)
        XCTAssertEqual(all.filter { $0.category == .queen }.count, 4)
        XCTAssertEqual(all.filter { $0.category == .bishop }.count, 4)
        XCTAssertEqual(all.filter { $0.category == .knight }.count, 4)
        XCTAssertEqual(all.filter { $0.category == .pawn }.count, 4)
        for card in all {
            XCTAssertFalse(card.name.isEmpty)
            XCTAssertFalse(card.originalText.isEmpty)
            XCTAssertFalse(card.rulesText.isEmpty)
            XCTAssertEqual(card.assetName, "card_\(card.id)")
            XCTAssertNotNil(PowerCardCatalog.card(card.id))
            XCTAssertNotNil(UIImage(named: card.assetName), "Missing card artwork \(card.assetName)")
        }
    }

    func testAllPieceAndBoardArtworkExists() {
        for theme in PieceTheme.allCases {
            for code in ["wK", "wQ", "wR", "wB", "wN", "wP", "bK", "bQ", "bR", "bB", "bN", "bP"] {
                let name = theme.assetPrefix + code
                XCTAssertNotNil(UIImage(named: name), "Missing piece artwork \(name)")
            }
        }
        for theme in BoardTheme.allCases {
            XCTAssertNotNil(UIImage(named: theme.assetName), "Missing board artwork \(theme.assetName)")
        }
        XCTAssertNotNil(UIImage(named: "menu_hero"))
        XCTAssertNotNil(UIImage(named: "bg_walnut"))
        XCTAssertNotNil(UIImage(named: "wall_block"))
    }

    func testDeckValidation() {
        let valid = ["king_royal_shield", "rook_cannon", "queen_sniper", "bishop_portal", "knight_fork", "pawn_pawn_rush"]
        XCTAssertNoThrow(try PowerDeckBuilder.validate(valid))
        XCTAssertTrue(PowerDeckBuilder.isValid(valid))

        XCTAssertThrowsError(try PowerDeckBuilder.validate(Array(valid.prefix(5)))) { error in
            XCTAssertEqual(error as? DeckError, .wrongCount(5))
        }
        XCTAssertThrowsError(try PowerDeckBuilder.validate(valid + ["rook_cannon"])) { error in
            XCTAssertEqual(error as? DeckError, .wrongCount(7))
        }
        let duplicate = ["king_royal_shield", "king_royal_shield", "queen_sniper", "bishop_portal", "knight_fork", "pawn_pawn_rush"]
        XCTAssertThrowsError(try PowerDeckBuilder.validate(duplicate)) { error in
            XCTAssertEqual(error as? DeckError, .duplicateCard("king_royal_shield"))
        }
        let unknown = ["not_a_card", "rook_cannon", "queen_sniper", "bishop_portal", "knight_fork", "pawn_pawn_rush"]
        XCTAssertThrowsError(try PowerDeckBuilder.validate(unknown)) { error in
            XCTAssertEqual(error as? DeckError, .unknownCard("not_a_card"))
        }
        XCTAssertFalse(PowerDeckBuilder.isValid([]))
        XCTAssertFalse(PowerDeckBuilder.isValid(unknown))
    }

    func testQuickDeckIsOneOfEachCategory() {
        for seed in UInt64(1)...UInt64(12) {
            let deck = PowerDeckBuilder.quickDeck(seed: seed)
            XCTAssertEqual(deck.count, 6)
            XCTAssertTrue(PowerDeckBuilder.isValid(deck))
            let categories = Set(deck.compactMap { PowerCardCatalog.card($0)?.category })
            XCTAssertEqual(categories.count, 6)
            XCTAssertEqual(PowerDeckBuilder.quickDeck(seed: seed), deck, "Seeded Quick Deck must be deterministic")
        }
    }

    func testQuickHandsAreDisjointAndBalanced() {
        let hands = PowerDeckBuilder.quickHands(seed: 99)
        XCTAssertEqual(hands.white.count, 6)
        XCTAssertEqual(hands.black.count, 6)
        XCTAssertEqual(Set(hands.white + hands.black).count, 12)
        XCTAssertTrue(PowerDeckBuilder.isValid(hands.white))
        XCTAssertTrue(PowerDeckBuilder.isValid(hands.black))
        XCTAssertEqual(Set(hands.white.compactMap { PowerCardCatalog.card($0)?.category }).count, 6)
        XCTAssertEqual(Set(hands.black.compactMap { PowerCardCatalog.card($0)?.category }).count, 6)
    }
}

// MARK: - Card tests

final class PowerChessCardTests: XCTestCase {
    // MARK: King cards

    func testRoyalShieldProtectsAndExpiresAfterOpponentTurn() throws {
        var game = newGame(ChessPosition.startFEN, white: ["king_royal_shield"])
        XCTAssertEqual(card("king_royal_shield").name, "Royal Shield")
        try game.beginCard("king_royal_shield")
        XCTAssertNil(game.pending)
        XCTAssertTrue(game.hasRoyalShield(.white))
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.hands.white.first?.used, true)
        XCTAssertEqual(game.lastEvent?.cardID, "king_royal_shield")
        XCTAssertEqual(game.lastEvent?.isCard, true)
        // The opponent completes a turn: the shield expires.
        _ = try game.makeMove(from: sq(4, 6), to: sq(4, 4))
        XCTAssertFalse(game.hasRoyalShield(.white))
        XCTAssertEqual(game.sideToMove, .white)
        assertRuleError(.cardAlreadyUsed) { try game.beginCard("king_royal_shield") }
    }

    func testRoyalRetreatTeleportsKingOnlyToSafeEmptySquares() throws {
        var game = newGame("4k3/8/8/8/8/8/8/4K3 w - - 0 1", white: ["king_royal_retreat"])
        try game.beginCard("king_royal_retreat")
        let pending = try XCTUnwrap(game.pending)
        XCTAssertTrue(pending.validSquares.contains(sq(0, 0)))
        XCTAssertFalse(pending.validSquares.contains(sq(3, 7))) // d8 is attacked by the e8 king
        XCTAssertFalse(pending.validSquares.contains(sq(4, 0))) // the king's own square
        assertRuleError(.invalidTarget("d8 is not a valid target for Royal Retreat.")) {
            try game.inputSquare(sq(3, 7))
        }
        try game.inputSquare(sq(0, 0))
        XCTAssertEqual(game.board[sq(0, 0)]?.kind, .king)
        XCTAssertEqual(game.board[sq(0, 0)]?.color, .white)
        XCTAssertNil(game.board[sq(4, 0)])
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.hands.white.first?.used, true)
        XCTAssertEqual(game.lastEvent?.cardID, "king_royal_retreat")
    }

    func testEmergencyCallRevivesACapturedPieceOnOwnHalf() throws {
        var game = newGame(ChessPosition.startFEN, white: ["king_emergency_call"])
        _ = try game.makeMove(from: sq(4, 1), to: sq(4, 3)) // 1. e4
        _ = try game.makeMove(from: sq(3, 6), to: sq(3, 4)) // 1... d5
        _ = try game.makeMove(from: sq(4, 3), to: sq(3, 4)) // 2. exd5
        _ = try game.makeMove(from: sq(3, 7), to: sq(3, 4)) // 2... Qxd5
        XCTAssertEqual(game.capturedByBlack.map(\.kind), [.pawn])
        try game.beginCard("king_emergency_call")
        let pending = try XCTUnwrap(game.pending)
        XCTAssertEqual(pending.options, ["pawn"])
        XCTAssertEqual(pending.optionLabels, ["Pawn"])
        XCTAssertTrue(pending.validSquares.isEmpty)
        try game.inputChoice("pawn")
        let placements = try XCTUnwrap(game.pending)
        XCTAssertEqual(placements.step, 1)
        XCTAssertTrue(placements.validSquares.contains(sq(0, 2))) // a3
        XCTAssertFalse(placements.validSquares.contains(sq(3, 1))) // d2 still holds White's own pawn
        XCTAssertFalse(placements.validSquares.contains(sq(3, 5))) // d6 is not on White's half
        assertRuleError(.invalidTarget("d6 is not a valid target for Emergency Call.")) {
            try game.inputSquare(sq(3, 5))
        }
        try game.inputSquare(sq(0, 2))
        XCTAssertEqual(game.board[sq(0, 2)]?.kind, .pawn)
        XCTAssertEqual(game.board[sq(0, 2)]?.color, .white)
        XCTAssertTrue(game.capturedByBlack.isEmpty)
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "king_emergency_call")
    }

    func testLastStandBlocksASlidingCheck() throws {
        var game = newGame("k3r3/8/8/8/8/8/8/4K1N1 w - - 0 1", white: ["king_last_stand"])
        XCTAssertTrue(game.isInCheck(.white))
        try game.beginCard("king_last_stand")
        let pending = try XCTUnwrap(game.pending)
        XCTAssertEqual(pending.validSquares, [sq(6, 0)]) // only the g1 knight can reach the e-file
        try game.inputSquare(sq(6, 0))
        let step = try XCTUnwrap(game.pending)
        XCTAssertEqual(step.step, 1)
        XCTAssertEqual(step.validSquares, [sq(4, 1), sq(4, 2), sq(4, 3), sq(4, 4), sq(4, 5), sq(4, 6)]) // the e-file between king and rook
        try game.inputSquare(sq(4, 1))
        XCTAssertEqual(game.board[sq(4, 1)]?.kind, .knight)
        XCTAssertNil(game.board[sq(6, 0)])
        XCTAssertFalse(game.isInCheck(.white))
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "king_last_stand")
    }

    // MARK: Rook cards

    func testRooksSprintMakesTwoRookMovesWithTheSameRook() throws {
        var game = newGame("4k3/8/8/8/8/8/8/R3K3 w - - 0 1", white: ["rook_rooks_sprint"])
        try game.beginCard("rook_rooks_sprint")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(0, 0)])
        try game.inputSquare(sq(0, 0))
        let first = try XCTUnwrap(game.pending)
        XCTAssertEqual(first.step, 1)
        XCTAssertTrue(first.validSquares.contains(sq(0, 3))) // a4
        XCTAssertFalse(first.validSquares.contains(sq(4, 0))) // cannot land on the own king
        assertRuleError(.invalidTarget("e1 is not a valid target for Rook's Sprint.")) {
            try game.inputSquare(sq(4, 0))
        }
        try game.inputSquare(sq(0, 3))
        let second = try XCTUnwrap(game.pending)
        XCTAssertEqual(second.step, 2)
        XCTAssertTrue(second.validSquares.contains(sq(7, 3))) // h4
        try game.inputSquare(sq(7, 3))
        XCTAssertEqual(game.board[sq(7, 3)]?.kind, .rook)
        XCTAssertNil(game.board[sq(0, 0)])
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "rook_rooks_sprint")
        XCTAssertEqual(game.hands.white.first?.used, true)
    }

    func testCastleWallBlocksMovementAndExpiresAfterOneOpponentTurn() throws {
        var game = newGame("4k3/8/8/8/8/8/8/R3K3 b - - 0 1", black: ["rook_castle_wall"])
        try game.beginCard("rook_castle_wall")
        let starts = try XCTUnwrap(game.pending).validSquares
        XCTAssertTrue(starts.contains(sq(0, 1))) // a2
        try game.inputSquare(sq(0, 1))
        let ends = try XCTUnwrap(game.pending)
        XCTAssertEqual(ends.step, 1)
        XCTAssertTrue(ends.validSquares.contains(sq(0, 1))) // one-square wall
        XCTAssertTrue(ends.validSquares.contains(sq(0, 3))) // a2-a4
        assertRuleError(.invalidTarget("a1 is not a valid target for Castle Wall.")) {
            try game.inputSquare(sq(0, 0))
        }
        try game.inputSquare(sq(0, 1))
        XCTAssertEqual(game.walls, [sq(0, 1)])
        XCTAssertEqual(game.sideToMove, .white)
        XCTAssertEqual(game.lastEvent?.cardID, "rook_castle_wall")
        XCTAssertEqual(game.hands.black.first?.used, true)
        // The a-file is blocked by the wall, so the rook cannot move past a2.
        let rookMoves = game.legalMoves.filter { $0.from == sq(0, 0) }.map(\.to)
        XCTAssertFalse(rookMoves.contains(sq(0, 2)))
        XCTAssertFalse(rookMoves.contains(sq(0, 3)))
        XCTAssertTrue(rookMoves.contains(sq(1, 0))) // b1 is still open
        // White finishes a turn and the wall disappears.
        _ = try game.makeMove(from: sq(4, 0), to: sq(4, 1))
        XCTAssertTrue(game.walls.isEmpty)
        XCTAssertEqual(game.sideToMove, .black)
        _ = try game.makeMove(from: sq(4, 7), to: sq(4, 6)) // black king moves; White is to move again
        let openRookMoves = game.legalMoves.filter { $0.from == sq(0, 0) }.map(\.to)
        XCTAssertTrue(openRookMoves.contains(sq(0, 3)))
    }

    func testRookCannonJumpsOverPieces() throws {
        var game = newGame("4k3/8/8/p7/8/P7/8/R3K3 w - - 0 1", white: ["rook_cannon"])
        try game.beginCard("rook_cannon")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(0, 0)])
        try game.inputSquare(sq(0, 0))
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(0, 4)]) // a5, over the own pawn on a3
        try game.inputSquare(sq(0, 4))
        XCTAssertNil(game.board[sq(0, 4)])
        XCTAssertEqual(game.board[sq(0, 0)]?.kind, .rook) // the rook does not move
        XCTAssertEqual(game.board[sq(0, 2)]?.kind, .pawn) // the blocker is untouched
        XCTAssertEqual(game.capturedByWhite.map(\.kind), [.pawn])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "rook_cannon")
    }

    func testRookTeleportToAnyEmptySafeSquare() throws {
        var game = newGame("4k3/8/8/8/8/8/8/R3K3 w - - 0 1", white: ["rook_teleport"])
        try game.beginCard("rook_teleport")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(0, 0)])
        try game.inputSquare(sq(0, 0))
        let dests = try XCTUnwrap(game.pending).validSquares
        XCTAssertTrue(dests.contains(sq(7, 7)))
        XCTAssertTrue(dests.contains(sq(4, 1)))
        XCTAssertFalse(dests.contains(sq(4, 0))) // own king square
        XCTAssertFalse(dests.contains(sq(4, 7))) // black king square
        assertRuleError(.invalidTarget("e1 is not a valid target for Rook Teleport.")) {
            try game.inputSquare(sq(4, 0))
        }
        try game.inputSquare(sq(7, 7))
        XCTAssertEqual(game.board[sq(7, 7)]?.kind, .rook)
        XCTAssertEqual(game.board[sq(7, 7)]?.color, .white)
        XCTAssertNil(game.board[sq(0, 0)])
        XCTAssertTrue(game.isInCheck(.black)) // Rh8 gives check along the 8th rank
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "rook_teleport")
    }

    // MARK: Queen cards

    func testSniperRemovesAnyEnemyPieceWhileQueenStays() throws {
        var game = newGame("1n2k2r/8/8/8/8/8/8/3QK3 w - - 0 1", white: ["queen_sniper"])
        try game.beginCard("queen_sniper")
        XCTAssertEqual(Set(try XCTUnwrap(game.pending).validSquares), [sq(1, 7), sq(7, 7)])
        assertRuleError(.invalidTarget("e8 is not a valid target for Sniper.")) {
            try game.inputSquare(sq(4, 7))
        }
        try game.inputSquare(sq(7, 7))
        XCTAssertNil(game.board[sq(7, 7)])
        XCTAssertEqual(game.board[sq(3, 0)]?.kind, .queen) // the queen stays on d1
        XCTAssertEqual(game.capturedByWhite.map(\.code), ["bR"])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "queen_sniper")
    }

    func testQueensGambitMovesQueenInAKnightShape() throws {
        var game = newGame("4k3/8/8/8/8/8/8/3QK3 w - - 0 1", white: ["queen_queens_gambit"])
        try game.beginCard("queen_queens_gambit")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(3, 0)])
        try game.inputSquare(sq(3, 0))
        let jumps = try XCTUnwrap(game.pending).validSquares
        XCTAssertEqual(Set(jumps), [sq(1, 1), sq(2, 2), sq(4, 2), sq(5, 1)])
        assertRuleError(.invalidTarget("e2 is not a valid target for Queen's Gambit.")) {
            try game.inputSquare(sq(4, 1))
        }
        try game.inputSquare(sq(5, 1))
        XCTAssertEqual(game.board[sq(5, 1)]?.kind, .queen)
        XCTAssertNil(game.board[sq(3, 0)])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "queen_queens_gambit")

        // The same card can capture a checking pawn on f2.
        var captureGame = newGame("4k3/8/8/8/8/8/5p2/3QK3 w - - 0 1", white: ["queen_queens_gambit"])
        XCTAssertTrue(captureGame.isInCheck(.white))
        try captureGame.beginCard("queen_queens_gambit")
        try captureGame.inputSquare(sq(3, 0))
        try captureGame.inputSquare(sq(5, 1)) // Qxf2
        XCTAssertEqual(captureGame.board[sq(5, 1)]?.kind, .queen)
        XCTAssertEqual(captureGame.board[sq(5, 1)]?.color, .white)
        XCTAssertEqual(captureGame.capturedByWhite.map(\.code), ["bP"])
        XCTAssertFalse(captureGame.isInCheck(.white))
        XCTAssertEqual(captureGame.sideToMove, .black)
    }

    func testRoyalDominanceCapturesTwoPiecesOnOneLine() throws {
        var game = newGame("4k3/8/p7/8/p7/8/8/Q3K3 w - - 0 1", white: ["queen_royal_dominance"])
        try game.beginCard("queen_royal_dominance")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(0, 0)])
        try game.inputSquare(sq(0, 0))
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(0, 3)]) // a4
        try game.inputSquare(sq(0, 3))
        let second = try XCTUnwrap(game.pending)
        XCTAssertEqual(second.step, 2)
        XCTAssertEqual(second.validSquares, [sq(0, 5)]) // a6
        XCTAssertTrue(second.allowsFinish)
        try game.inputSquare(sq(0, 5))
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.board[sq(0, 5)]?.kind, .queen)
        XCTAssertNil(game.board[sq(0, 3)])
        XCTAssertNil(game.board[sq(0, 0)])
        XCTAssertEqual(game.capturedByWhite.count, 2)
        XCTAssertTrue(game.capturedByWhite.allSatisfy { $0.kind == .pawn })
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "queen_royal_dominance")
    }

    func testRoyalDominanceCanFinishAfterOneCapture() throws {
        var game = newGame("4k3/8/p7/8/p7/8/8/Q3K3 w - - 0 1", white: ["queen_royal_dominance"])
        try game.beginCard("queen_royal_dominance")
        try game.inputSquare(sq(0, 0))
        try game.inputSquare(sq(0, 3))
        XCTAssertNotNil(game.pending)
        try game.finishCard()
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.board[sq(0, 3)]?.kind, .queen)
        XCTAssertEqual(game.board[sq(0, 5)]?.code, "bP") // the second pawn stays
        XCTAssertEqual(game.capturedByWhite.count, 1)
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "queen_royal_dominance")
        XCTAssertEqual(game.hands.white.first?.used, true)
    }

    func testChaosMoveTeleportsQueenIgnoringPieces() throws {
        var game = newGame("4k3/8/8/8/8/4p3/8/3QK3 w - - 0 1", white: ["queen_chaos_move"])
        try game.beginCard("queen_chaos_move")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(3, 0)])
        try game.inputSquare(sq(3, 0))
        let dests = try XCTUnwrap(game.pending).validSquares
        XCTAssertTrue(dests.contains(sq(4, 2))) // e3, occupied by an enemy pawn
        XCTAssertTrue(dests.contains(sq(7, 7)))
        XCTAssertFalse(dests.contains(sq(4, 0))) // own king
        XCTAssertFalse(dests.contains(sq(4, 7))) // black king
        assertRuleError(.invalidTarget("e1 is not a valid target for Chaos Move.")) {
            try game.inputSquare(sq(4, 0))
        }
        try game.inputSquare(sq(4, 2))
        XCTAssertEqual(game.board[sq(4, 2)]?.kind, .queen)
        XCTAssertEqual(game.board[sq(4, 2)]?.color, .white)
        XCTAssertEqual(game.capturedByWhite.map(\.code), ["bP"])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "queen_chaos_move")
    }

    // MARK: Bishop cards

    func testLongShotCapturesOnLongDiagonalsOnly() throws {
        var game = newGame("4k3/1n6/8/8/4p3/8/6r1/2B1K3 w - - 0 1", white: ["bishop_long_shot"])
        try game.beginCard("bishop_long_shot")
        let targets = Set(try XCTUnwrap(game.pending).validSquares)
        XCTAssertEqual(targets, [sq(1, 6), sq(4, 3), sq(6, 1)]) // b7, e4, g2
        assertRuleError(.invalidTarget("a2 is not a valid target for Long Shot.")) {
            try game.inputSquare(sq(0, 1))
        }
        try game.inputSquare(sq(6, 1))
        XCTAssertNil(game.board[sq(6, 1)])
        XCTAssertEqual(game.board[sq(2, 0)]?.kind, .bishop) // the bishop stays on c1
        XCTAssertEqual(game.board[sq(1, 6)]?.kind, .knight)
        XCTAssertEqual(game.capturedByWhite.map(\.code), ["bR"])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "bishop_long_shot")
    }

    func testBishopPortalKeepsSquareColour() throws {
        var game = newGame("4k3/8/8/8/8/8/8/2B1K3 w - - 0 1", white: ["bishop_portal"])
        try game.beginCard("bishop_portal")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(2, 0)])
        try game.inputSquare(sq(2, 0))
        let dests = try XCTUnwrap(game.pending).validSquares
        XCTAssertTrue(dests.contains(sq(7, 5))) // h6, same colour
        XCTAssertTrue(dests.contains(sq(0, 2))) // a3, same colour
        XCTAssertFalse(dests.contains(sq(7, 6))) // h7, other colour
        XCTAssertFalse(dests.contains(sq(4, 0))) // own king
        XCTAssertTrue(dests.allSatisfy { ($0.file + $0.rank) % 2 == 0 })
        assertRuleError(.invalidTarget("h7 is not a valid target for Bishop Portal.")) {
            try game.inputSquare(sq(7, 6))
        }
        try game.inputSquare(sq(7, 5))
        XCTAssertEqual(game.board[sq(7, 5)]?.kind, .bishop)
        XCTAssertNil(game.board[sq(2, 0)])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "bishop_portal")
    }

    func testDiagonalBarrageCapturesTwoTargetsOnDifferentDiagonals() throws {
        var game = newGame("4k3/8/1p3p2/8/3B4/8/1p6/4K3 w - - 0 1", white: ["bishop_diagonal_barrage"])
        try game.beginCard("bishop_diagonal_barrage")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(3, 3)]) // bishop d4
        try game.inputSquare(sq(3, 3))
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(1, 1), sq(1, 5), sq(5, 5)]) // b2, b6, f6
        try game.inputSquare(sq(5, 5)) // f6
        let second = try XCTUnwrap(game.pending)
        XCTAssertEqual(second.step, 2)
        XCTAssertEqual(second.validSquares, [sq(1, 1), sq(1, 5)]) // b2 and b6
        XCTAssertTrue(second.allowsFinish)
        try game.inputSquare(sq(1, 5)) // b6
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.capturedByWhite.count, 2)
        XCTAssertTrue(game.capturedByWhite.allSatisfy { $0.kind == .pawn })
        XCTAssertEqual(game.board[sq(3, 3)]?.kind, .bishop) // the bishop stays
        XCTAssertEqual(game.board[sq(1, 1)]?.code, "bP") // b2 remains
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "bishop_diagonal_barrage")
    }

    func testDiagonalBarrageCanFinishWithOneCapture() throws {
        var game = newGame("4k3/8/1p3p2/8/3B4/8/1p6/4K3 w - - 0 1", white: ["bishop_diagonal_barrage"])
        try game.beginCard("bishop_diagonal_barrage")
        try game.inputSquare(sq(3, 3))
        try game.inputSquare(sq(5, 5))
        try game.finishCard()
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.capturedByWhite.count, 1)
        XCTAssertNil(game.board[sq(5, 5)])
        XCTAssertEqual(game.board[sq(1, 5)]?.code, "bP")
        XCTAssertEqual(game.board[sq(1, 1)]?.code, "bP")
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.hands.white.first?.used, true)
    }

    func testColorControlProtectsPiecesOnTheBishopsColour() throws {
        var game = newGame("4k3/8/8/8/8/8/8/2B1K3 w - - 0 1", white: ["bishop_color_control"])
        try game.beginCard("bishop_color_control")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(2, 0)])
        try game.inputSquare(sq(2, 0))
        XCTAssertNil(game.pending)
        // c1 bishop and e1 king both stand on even (file + rank) squares.
        let bishopID = try XCTUnwrap(game.board[sq(2, 0)]).id
        let kingID = try XCTUnwrap(game.board[sq(4, 0)]).id
        XCTAssertEqual(game.effectiveProtectedPieceIDs(for: .white), Set([bishopID, kingID]))
        XCTAssertFalse(game.isInCheck(.black))
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "bishop_color_control")
        XCTAssertEqual(game.lastEvent?.parity, 0)
        _ = try game.makeMove(from: sq(4, 7), to: sq(4, 6)) // Ke7
        XCTAssertTrue(game.effectiveProtectedPieceIDs(for: .white).isEmpty)
        XCTAssertEqual(game.sideToMove, .white)
    }

    // MARK: Knight cards

    func testKnightJumpMovesWithinThreeSpacesAndCaptures() throws {
        var game = newGame("4k3/8/8/8/8/2p5/8/1N2K3 w - - 0 1", white: ["knight_knight_jump"])
        try game.beginCard("knight_knight_jump")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(1, 0)])
        try game.inputSquare(sq(1, 0))
        let dests = try XCTUnwrap(game.pending).validSquares
        XCTAssertTrue(dests.contains(sq(2, 2))) // c3, occupied by an enemy pawn
        XCTAssertTrue(dests.contains(sq(3, 3))) // d4, a king's distance of 3
        XCTAssertFalse(dests.contains(sq(7, 0))) // h1 is too far
        XCTAssertFalse(dests.contains(sq(4, 0))) // own king
        XCTAssertFalse(dests.contains(sq(4, 7))) // black king
        assertRuleError(.invalidTarget("h1 is not a valid target for Knight Jump.")) {
            try game.inputSquare(sq(7, 0))
        }
        try game.inputSquare(sq(2, 2))
        XCTAssertEqual(game.board[sq(2, 2)]?.kind, .knight)
        XCTAssertEqual(game.board[sq(2, 2)]?.color, .white)
        XCTAssertNil(game.board[sq(1, 0)])
        XCTAssertEqual(game.capturedByWhite.map(\.code), ["bP"])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "knight_knight_jump")
    }

    func testDoubleJumpMakesTwoKnightMoves() throws {
        var game = newGame("4k3/8/8/3p4/8/8/8/1N2K3 w - - 0 1", white: ["knight_double_jump"])
        try game.beginCard("knight_double_jump")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(1, 0)])
        try game.inputSquare(sq(1, 0))
        XCTAssertEqual(Set(try XCTUnwrap(game.pending).validSquares), [sq(0, 2), sq(2, 2), sq(3, 1)])
        try game.inputSquare(sq(2, 2)) // Nc3
        let second = try XCTUnwrap(game.pending)
        XCTAssertEqual(second.step, 2)
        XCTAssertTrue(second.validSquares.contains(sq(3, 4))) // Nxd5
        try game.inputSquare(sq(3, 4))
        XCTAssertEqual(game.board[sq(3, 4)]?.kind, .knight)
        XCTAssertEqual(game.board[sq(3, 4)]?.color, .white)
        XCTAssertNil(game.board[sq(2, 2)])
        XCTAssertNil(game.board[sq(1, 0)])
        XCTAssertEqual(game.capturedByWhite.map(\.code), ["bP"])
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "knight_double_jump")
    }

    func testForkCapturesTwoPiecesWithOneKnight() throws {
        var game = newGame("4k3/5p2/8/4p1p1/8/5N2/8/4K3 w - - 0 1", white: ["knight_fork"])
        try game.beginCard("knight_fork")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(5, 2)]) // f3
        try game.inputSquare(sq(5, 2))
        let first = try XCTUnwrap(game.pending)
        XCTAssertEqual(first.step, 1)
        XCTAssertEqual(Set(first.validSquares), [sq(4, 4), sq(6, 4)]) // e5 or g5
        try game.inputSquare(sq(4, 4)) // Nxe5
        let second = try XCTUnwrap(game.pending)
        XCTAssertEqual(second.step, 2)
        XCTAssertEqual(second.validSquares, [sq(5, 6)]) // f7 is forked from e5
        try game.inputSquare(sq(5, 6)) // Nxf7 too
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.capturedByWhite.count, 2)
        XCTAssertTrue(game.capturedByWhite.allSatisfy { $0.kind == .pawn })
        XCTAssertEqual(game.board[sq(4, 4)]?.kind, .knight)
        XCTAssertEqual(game.board[sq(4, 4)]?.color, .white)
        XCTAssertNil(game.board[sq(5, 2)])
        XCTAssertEqual(game.capturedByWhite.map(\.code), ["bP", "bP"])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "knight_fork")
    }

    func testKnightSwapExchangesPlacesWithAnyNonKingPiece() throws {
        var game = newGame("4k3/7p/8/8/8/8/P7/1N2K3 w - - 0 1", white: ["knight_swap"])
        let knightID = try XCTUnwrap(game.board[sq(1, 0)]).id
        let pawnID = try XCTUnwrap(game.board[sq(7, 6)]).id
        try game.beginCard("knight_swap")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(1, 0)])
        try game.inputSquare(sq(1, 0))
        let partners = try XCTUnwrap(game.pending).validSquares
        XCTAssertEqual(Set(partners), [sq(0, 1), sq(7, 6)]) // own pawn a2 or enemy pawn h7
        try game.inputSquare(sq(7, 6))
        XCTAssertEqual(game.board[sq(7, 6)]?.code, "wN")
        XCTAssertEqual(game.board[sq(7, 6)]?.id, knightID)
        XCTAssertEqual(game.board[sq(1, 0)]?.code, "bP")
        XCTAssertEqual(game.board[sq(1, 0)]?.id, pawnID)
        XCTAssertTrue(game.capturedByWhite.isEmpty) // a swap is not a capture
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "knight_swap")

        // Swapping with the h8 rook would expose the white king to it on b1.
        var unsafeGame = newGame("4k2r/8/8/8/8/8/8/1N2K3 w - - 0 1", white: ["knight_swap"])
        assertRuleError(.noValidTarget("No knight can swap safely with another piece.")) {
            try unsafeGame.beginCard("knight_swap")
        }
    }

    // MARK: Pawn cards

    func testEnPassantCardPerformsALegalEnPassantCapture() throws {
        var game = newGame("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1", white: ["pawn_en_passant"])
        try game.beginCard("pawn_en_passant")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(4, 4)]) // e5 pawn
        try game.inputSquare(sq(4, 4))
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(3, 5)]) // d6
        try game.inputSquare(sq(3, 5))
        XCTAssertEqual(game.board[sq(3, 5)]?.code, "wP")
        XCTAssertNil(game.board[sq(3, 4)]) // the d5 pawn was removed
        XCTAssertNil(game.board[sq(4, 4)])
        XCTAssertEqual(game.capturedByWhite.map(\.code), ["bP"])
        XCTAssertNil(game.position.enPassant)
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "pawn_en_passant")
        XCTAssertEqual(game.lastEvent?.squares, [sq(4, 4), sq(3, 5), sq(3, 4)])

        var noTarget = newGame(ChessPosition.startFEN, white: ["pawn_en_passant"])
        assertRuleError(.noValidTarget("No enemy pawn just moved two squares into an en passant capture.")) {
            try noTarget.beginCard("pawn_en_passant")
        }
    }

    func testPromotionBoostTransformsAPawnAnywhere() throws {
        for kind in [PieceKind.queen, .rook, .bishop, .knight] {
            var game = newGame("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1", white: ["pawn_promotion_boost"])
            let pawnID = try XCTUnwrap(game.board[sq(4, 1)]).id
            try game.beginCard("pawn_promotion_boost")
            XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(4, 1)])
            try game.inputSquare(sq(4, 1))
            let choice = try XCTUnwrap(game.pending)
            XCTAssertEqual(choice.options, ["queen", "rook", "bishop", "knight"])
            XCTAssertEqual(choice.optionLabels, ["Queen", "Rook", "Bishop", "Knight"])
            XCTAssertTrue(choice.validSquares.isEmpty)
            assertRuleError(.invalidChoice) { try game.inputChoice("king") }
            try game.inputChoice(kind.rawValue)
            XCTAssertEqual(game.board[sq(4, 1)]?.kind, kind)
            XCTAssertEqual(game.board[sq(4, 1)]?.color, .white)
            XCTAssertEqual(game.board[sq(4, 1)]?.id, pawnID)
            XCTAssertNil(game.pending)
            XCTAssertEqual(game.sideToMove, .black)
            XCTAssertEqual(game.hands.white.first?.used, true)
            XCTAssertEqual(game.lastEvent?.cardID, "pawn_promotion_boost")
        }
    }

    func testPawnRushMovesTwoSquaresAndKeepsEnPassantOnlyFromHomeRank() throws {
        var game = newGame("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1", white: ["pawn_pawn_rush"])
        try game.beginCard("pawn_pawn_rush")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(4, 1)])
        try game.inputSquare(sq(4, 1))
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(4, 3)])
        try game.inputSquare(sq(4, 3))
        XCTAssertEqual(game.board[sq(4, 3)]?.kind, .pawn)
        XCTAssertNil(game.board[sq(4, 1)])
        XCTAssertEqual(game.position.enPassant, sq(4, 2)) // passed-over square e3
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "pawn_pawn_rush")

        // From any other rank the rush is still allowed but gives no en passant right.
        var secondGame = newGame("4k3/8/8/8/4P3/8/8/4K3 w - - 0 1", white: ["pawn_pawn_rush"])
        try secondGame.beginCard("pawn_pawn_rush")
        try secondGame.inputSquare(sq(4, 3))
        try secondGame.inputSquare(sq(4, 5))
        XCTAssertEqual(secondGame.board[sq(4, 5)]?.kind, .pawn)
        XCTAssertNil(secondGame.position.enPassant)
        XCTAssertEqual(secondGame.sideToMove, .black)

        // A rush may not enter the last rank.
        var blockedGame = newGame("4k3/8/3P4/8/8/8/8/4K3 w - - 0 1", white: ["pawn_pawn_rush"])
        assertRuleError(.noValidTarget("No pawn has two empty squares ahead and a safe path.")) {
            try blockedGame.beginCard("pawn_pawn_rush")
        }
    }

    func testSacrificeRemovesPawnAndEnemyPieceThenEmergencyCallCanReviveIt() throws {
        var game = newGame("4k3/8/8/7r/8/8/4P3/4K3 w - - 0 1", white: ["pawn_sacrifice", "king_emergency_call"])
        XCTAssertEqual(game.board[sq(7, 4)]?.code, "bR")
        try game.beginCard("pawn_sacrifice")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(4, 1)])
        try game.inputSquare(sq(4, 1))
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(7, 4)])
        try game.inputSquare(sq(7, 4))
        XCTAssertNil(game.pending)
        XCTAssertNil(game.board[sq(4, 1)])
        XCTAssertNil(game.board[sq(7, 4)])
        XCTAssertEqual(game.capturedByWhite.map(\.code), ["bR"])
        XCTAssertEqual(game.capturedByBlack.map(\.code), ["wP"])
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.lastEvent?.cardID, "pawn_sacrifice")
        // Black moves, then White brings the sacrificed pawn back.
        _ = try game.makeMove(from: sq(4, 7), to: sq(4, 6)) // Ke7
        try game.beginCard("king_emergency_call")
        let options = try XCTUnwrap(game.pending)
        XCTAssertEqual(options.options, ["pawn"])
        try game.inputChoice("pawn")
        XCTAssertTrue(try XCTUnwrap(game.pending).validSquares.contains(sq(4, 1)))
        try game.inputSquare(sq(4, 1))
        XCTAssertEqual(game.board[sq(4, 1)]?.code, "wP")
        XCTAssertTrue(game.capturedByBlack.isEmpty)
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.hands.white.filter { $0.used }.count, 2)
    }

    // MARK: Rules and state

    func testDefaultInitializerDealsBalancedHands() {
        let game = PowerChessGame()
        XCTAssertEqual(game.hands.white.count, 6)
        XCTAssertEqual(game.hands.black.count, 6)
        XCTAssertTrue(PowerDeckBuilder.isValid(game.hands.white.map(\.cardID)))
        XCTAssertTrue(PowerDeckBuilder.isValid(game.hands.black.map(\.cardID)))
        XCTAssertTrue(game.hands.white.allSatisfy { !$0.used })
        XCTAssertTrue(game.hands.black.allSatisfy { !$0.used })
        XCTAssertEqual(game.sideToMove, .white)
        XCTAssertEqual(game.status.kind, .ongoing)
        XCTAssertEqual(game.legalMoves.count, 20)
    }

    func testCardErrorsForWrongCardPendingAndNormalMoves() throws {
        var noQueen = newGame("4k3/8/8/8/8/8/8/4K3 w - - 0 1", white: ["queen_chaos_move"])
        assertRuleError(.noCardInProgress) { try noQueen.inputSquare(sq(0, 0)) }
        assertRuleError(.cardNotInHand) { try noQueen.beginCard("rook_cannon") }
        assertRuleError(.noValidTarget("No queen can make a safe chaos move.")) {
            try noQueen.beginCard("queen_chaos_move")
        }

        var wallGame = newGame("4k3/8/8/8/8/8/8/R3K3 w - - 0 1", white: ["rook_castle_wall", "rook_teleport"])
        try wallGame.beginCard("rook_castle_wall")
        XCTAssertNotNil(wallGame.pending)
        assertRuleError(.cardInProgress) { try wallGame.beginCard("rook_teleport") }
        assertRuleError(.cardInProgress) { _ = try wallGame.makeMove(from: sq(4, 0), to: sq(4, 1)) }
        try wallGame.cancelCard()
        XCTAssertNil(wallGame.pending)
        XCTAssertEqual(wallGame.sideToMove, .white)
        XCTAssertFalse(wallGame.hands.white[0].used)
        assertRuleError(.noCardInProgress) { try wallGame.cancelCard() }
        assertRuleError(.cannotFinishNow) { try wallGame.finishCard() }
        assertRuleError(.illegalMove) { _ = try wallGame.makeMove(from: sq(4, 0), to: sq(4, 2)) }
        // The cancelled card is still available.
        try wallGame.beginCard("rook_teleport")
        XCTAssertEqual(try XCTUnwrap(wallGame.pending).cardID, "rook_teleport")
    }

    func testCancelRollsBackFirstCaptureAndLeavesCardUnused() throws {
        var game = newGame("4k3/5p2/8/4p1p1/8/5N2/8/4K3 w - - 0 1", white: ["knight_fork"])
        try game.beginCard("knight_fork")
        try game.inputSquare(sq(5, 2))
        try game.inputSquare(sq(4, 4)) // captures e5 and waits for the second target
        XCTAssertNotNil(game.pending)
        XCTAssertEqual(game.board[sq(4, 4)]?.code, "wN") // the knight captured on e5 and waits there
        XCTAssertEqual(game.capturedByWhite.count, 1)
        try game.cancelCard()
        XCTAssertNil(game.pending)
        XCTAssertEqual(game.board[sq(4, 4)]?.code, "bP") // pawn e5 is restored
        XCTAssertEqual(game.board[sq(5, 2)]?.code, "wN") // knight is back on f3
        XCTAssertTrue(game.capturedByWhite.isEmpty)
        XCTAssertEqual(game.sideToMove, .white)
        XCTAssertEqual(game.hands.white.first?.used, false)
        // The card can be played again after cancelling.
        try game.beginCard("knight_fork")
        XCTAssertEqual(try XCTUnwrap(game.pending).validSquares, [sq(5, 2)])
    }

    func testFinishIsRejectedWhenTheCardCannotFinishEarly() throws {
        var game = newGame("4k3/5p2/8/4p1p1/8/5N2/8/4K3 w - - 0 1", white: ["knight_fork"])
        try game.beginCard("knight_fork")
        try game.inputSquare(sq(5, 2))
        try game.inputSquare(sq(4, 4))
        XCTAssertEqual(game.pending?.allowsFinish, false)
        assertRuleError(.cannotFinishNow) { try game.finishCard() }
        XCTAssertNotNil(game.pending)
    }

    func testPowerGameDetectsFoolsMateAndBlocksFurtherActions() throws {
        var game = newGame(ChessPosition.startFEN, white: ["king_royal_shield"], black: ["rook_teleport"])
        _ = try game.makeMove(from: sq(5, 1), to: sq(5, 2)) // f3
        _ = try game.makeMove(from: sq(4, 6), to: sq(4, 4)) // e5
        _ = try game.makeMove(from: sq(6, 1), to: sq(6, 3)) // g4
        let mate = try game.makeMove(from: sq(3, 7), to: sq(7, 3)) // Qh4#
        XCTAssertTrue(mate.isCheckmate)
        XCTAssertTrue(mate.isCheck)
        XCTAssertEqual(mate.displayNotation, "Qh4#")
        XCTAssertEqual(game.status.kind, .checkmate)
        XCTAssertEqual(game.status.winner, .black)
        XCTAssertTrue(game.legalMoves.isEmpty)
        XCTAssertEqual(game.events.last?.isCheckmate, true)
        assertRuleError(.gameOver) { try game.beginCard("king_royal_shield") }
        assertRuleError(.gameOver) { _ = try game.makeMove(from: sq(0, 1), to: sq(0, 2)) }
    }

    func testPromotionMoveRequiresAChoice() throws {
        var game = newGame("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
        assertRuleError(.promotionRequired) { _ = try game.makeMove(from: sq(0, 6), to: sq(0, 7)) }
        let event = try game.makeMove(from: sq(0, 6), to: sq(0, 7), promotion: .knight)
        XCTAssertEqual(game.board[sq(0, 7)]?.kind, .knight)
        XCTAssertEqual(game.board[sq(0, 7)]?.color, .white)
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertFalse(event.isCheck) // a knight on a8 does not check the king on e8
    }

    func testResignAgreeDrawAndTimeout() throws {
        var resigned = newGame(ChessPosition.startFEN, white: ["king_royal_shield"])
        try resigned.beginCard("king_royal_shield")
        resigned.resign(by: .white)
        XCTAssertEqual(resigned.status.kind, .resigned)
        XCTAssertEqual(resigned.status.winner, .black)
        XCTAssertNil(resigned.pending)
        assertRuleError(.gameOver) { try resigned.beginCard("king_royal_shield") }

        var drawn = newGame(ChessPosition.startFEN, white: ["king_royal_shield"])
        drawn.agreeDraw()
        XCTAssertEqual(drawn.status.kind, .drawAgreed)
        XCTAssertTrue(drawn.status.isDraw)

        var timed = newGame(ChessPosition.startFEN, white: ["king_royal_shield"])
        timed.claimTimeout(loser: .white)
        XCTAssertEqual(timed.status.kind, .timeout)
        XCTAssertEqual(timed.status.winner, .black)
    }

    func testGameStateIsCodableIncludingPendingCard() throws {
        var game = newGame("4k3/7p/8/8/8/8/P7/1N2K3 w - - 0 1", white: ["knight_swap"], black: ["pawn_pawn_rush"])
        try game.beginCard("knight_swap")
        try game.inputSquare(sq(1, 0))
        let data = try JSONEncoder().encode(game)
        var restored = try JSONDecoder().decode(PowerChessGame.self, from: data)
        XCTAssertEqual(restored.pending, game.pending)
        XCTAssertEqual(restored.position.fen, game.position.fen)
        XCTAssertEqual(restored.hands, game.hands)
        try restored.inputSquare(sq(7, 6))
        XCTAssertEqual(restored.board[sq(7, 6)]?.code, "wN")
        XCTAssertEqual(restored.board[sq(1, 0)]?.code, "bP")
        XCTAssertEqual(restored.sideToMove, .black)
        XCTAssertNil(restored.pending)
        XCTAssertEqual(restored.hands.white.first?.used, true)
    }

    func testThreefoldRepetitionAlsoWorksInPowerChess() throws {
        var game = newGame(ChessPosition.startFEN)
        let cycle: [(Int, Int)] = [(sq(6, 0), sq(5, 2)), (sq(6, 7), sq(5, 5)), (sq(5, 2), sq(6, 0)), (sq(5, 5), sq(6, 7))]
        for (from, to) in cycle {
            _ = try game.makeMove(from: from, to: to)
        }
        for (from, to) in cycle.dropLast() {
            _ = try game.makeMove(from: from, to: to)
        }
        XCTAssertEqual(game.status.kind, .ongoing)
        _ = try game.makeMove(from: cycle.last!.0, to: cycle.last!.1)
        XCTAssertEqual(game.status.kind, .threefoldRepetition)
        XCTAssertTrue(game.status.isDraw)
    }
}
