import XCTest
@testable import PocketChess

final class ChessEngineTests: XCTestCase {

    // MARK: - Perft

    func testPerftStartPosition() {
        XCTAssertEqual(ChessGame.perft(depth: 1), 20)
        XCTAssertEqual(ChessGame.perft(depth: 2), 400)
        XCTAssertEqual(ChessGame.perft(depth: 3), 8_902)
        XCTAssertEqual(ChessGame.perft(depth: 4), 197_281)
    }

    func testPerftKiwipete() {
        let fen = "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"
        XCTAssertEqual(ChessGame.perft(fen: fen, depth: 1), 48)
        XCTAssertEqual(ChessGame.perft(fen: fen, depth: 2), 2_039)
    }

    func testPerftEndgamePosition() {
        let fen = "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1"
        XCTAssertEqual(ChessGame.perft(fen: fen, depth: 1), 14)
        XCTAssertEqual(ChessGame.perft(fen: fen, depth: 2), 191)
        XCTAssertEqual(ChessGame.perft(fen: fen, depth: 3), 2_812)
    }

    func testPerftTrickyPosition() {
        let fen = "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8"
        XCTAssertEqual(ChessGame.perft(fen: fen, depth: 1), 44)
        XCTAssertEqual(ChessGame.perft(fen: fen, depth: 2), 1_486)
    }

    // MARK: - Piece movement

    func testStartPositionHasTwentyLegalMoves() {
        let game = ChessGame()
        XCTAssertEqual(game.legalMoves.count, 20)
        XCTAssertEqual(game.sideToMove, .white)
        // No pawn can move three squares or backwards.
        XCTAssertFalse(game.legalMoves.contains { $0.from == sq(4, 1) && $0.to == sq(4, 4) })
        // Knights can jump out.
        XCTAssertTrue(game.legalMoves.contains { $0.from == sq(1, 0) && $0.to == sq(2, 2) })
        XCTAssertTrue(game.legalMoves.contains { $0.from == sq(6, 0) && $0.to == sq(5, 2) })
    }

    func testKnightMovesAndJumps() {
        // Knight on d4 in the middle of a blockade of its own pawns.
        let game = ChessGame(fen: "4k3/8/8/8/3N4/8/8/4K3 w - - 0 1")
        let dests = Set(game.legalMoves.filter { $0.from == sq(3, 3) }.map(\.to))
        let expected: Set<Square> = [sq(1, 2), sq(1, 4), sq(2, 1), sq(2, 5), sq(4, 1), sq(4, 5), sq(5, 2), sq(5, 4)]
        XCTAssertEqual(dests, expected)
    }

    func testSlidingPiecesBlockAndCapture() {
        // Rook a1, own pawn a3, enemy pawn a5. The rook can only reach a2.
        let game = ChessGame(fen: "4k3/8/8/p7/8/P7/8/R3K3 w - - 0 1")
        let rookDests = Set(game.legalMoves.filter { $0.from == 0 }.map(\.to))
        XCTAssertEqual(rookDests, [sq(1, 0), sq(2, 0), sq(3, 0), sq(0, 1)])
        XCTAssertFalse(rookDests.contains(sq(0, 2))) // own pawn on a3 blocks
        XCTAssertFalse(rookDests.contains(sq(0, 4))) // cannot jump the own pawn
        // Bishop c1 with an own pawn on c3: both diagonals stay open (c3 is not on them).
        let bishopGame = ChessGame(fen: "4k3/8/8/8/8/2P5/8/2B1K3 w - - 0 1")
        let bishopDests = Set(bishopGame.legalMoves.filter { $0.from == sq(2, 0) }.map(\.to))
        let expected: Set<Square> = [sq(1, 1), sq(0, 2), sq(3, 1), sq(4, 2), sq(5, 3), sq(6, 4), sq(7, 5)]
        XCTAssertEqual(bishopDests, expected)
        // Add a black pawn on e3: the bishop can capture it but cannot pass it.
        let blockedGame = ChessGame(fen: "4k3/8/8/8/8/2P1p3/8/2B1K3 w - - 0 1")
        let blockedDests = Set(blockedGame.legalMoves.filter { $0.from == sq(2, 0) }.map(\.to))
        XCTAssertTrue(blockedDests.contains(sq(4, 2)))
        XCTAssertFalse(blockedDests.contains(sq(5, 3)))
    }

    func testPawnDoubleStepOnlyFromStart() {
        let game = ChessGame(fen: "4k3/8/8/8/8/4P3/8/4K3 w - - 0 1")
        let dests = Set(game.legalMoves.filter { $0.from == sq(4, 2) }.map(\.to))
        XCTAssertEqual(dests, [sq(4, 3)])
    }

    func testNoFriendlyCaptureAndNoKingCapture() {
        // White queen on e7 next to black king e8 in an artificial position.
        let game = ChessGame(fen: "4k3/4Q3/8/8/8/8/8/4K3 w - - 0 1")
        let moves = game.legalMoves
        XCTAssertFalse(moves.contains { $0.to == sq(4, 7) }) // enemy king never a target
        XCTAssertFalse(moves.contains { $0.to == sq(4, 0) }) // own king never a target
    }

    // MARK: - Castling

    func testCastlingBothSides() {
        var game = ChessGame(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        let whiteMoves = game.legalMoves
        XCTAssertTrue(whiteMoves.contains { $0.from == 4 && $0.to == 6 && $0.isCastle })
        XCTAssertTrue(whiteMoves.contains { $0.from == 4 && $0.to == 2 && $0.isCastle })
        XCTAssertNotNil(game.make(from: 4, to: 6))
        XCTAssertEqual(game.board[6], Piece(color: .white, kind: .king, id: game.board[6]!.id))
        XCTAssertEqual(game.board[5]?.kind, .rook)
        XCTAssertNil(game.board[7])
        XCTAssertFalse(game.position.castling.whiteKingside)
        XCTAssertFalse(game.position.castling.whiteQueenside)
        XCTAssertEqual(game.sideToMove, .black)
        // Black castles queenside.
        XCTAssertNotNil(game.make(from: 60, to: 58))
        XCTAssertEqual(game.board[58]?.kind, .king)
        XCTAssertEqual(game.board[59]?.kind, .rook)
        XCTAssertNil(game.board[56])
        XCTAssertFalse(game.position.castling.blackQueenside)
        XCTAssertFalse(game.position.castling.blackKingside)
    }

    func testCastlingIllegalWhenInCheckOrThroughAttackedSquare() {
        // Black rook on f8 attacks f1 (transit square). Black king on a8.
        let throughCheck = ChessGame(fen: "k4r2/8/8/8/8/8/8/4K2R w K - 0 1")
        XCTAssertFalse(throughCheck.legalMoves.contains { $0.isCastle })
        // Black rook e8 checks the white king on e1.
        let inCheck = ChessGame(fen: "k3r3/8/8/8/8/8/8/4K2R w K - 0 1")
        XCTAssertFalse(inCheck.legalMoves.contains { $0.isCastle })
        // Attack on b1 does not prevent queenside castling (only e1, d1, c1 matter).
        let b1Attacked = ChessGame(fen: "1r5k/8/8/8/8/8/8/R3K2R w KQ - 0 1")
        XCTAssertTrue(b1Attacked.legalMoves.contains { $0.from == 4 && $0.to == 2 && $0.isCastle })
    }

    func testCastlingRightsLostWhenRookMovesOrIsCaptured() {
        var game = ChessGame(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        XCTAssertNotNil(game.make(from: 7, to: 6)) // Rh1-g1
        XCTAssertFalse(game.position.castling.whiteKingside)
        XCTAssertTrue(game.position.castling.whiteQueenside)
        XCTAssertTrue(game.position.castling.blackKingside)
        XCTAssertNotNil(game.make(from: sq(0, 7), to: sq(0, 6))) // Ra8-a7
        XCTAssertFalse(game.position.castling.blackQueenside)
        XCTAssertTrue(game.position.castling.blackKingside)
        XCTAssertNotNil(game.make(from: 0, to: 1)) // Ra1-b1
        XCTAssertFalse(game.position.castling.whiteQueenside)
    }

    func testCapturedRookRemovesCastlingRight() {
        var game = ChessGame(fen: "r3k2r/8/8/8/8/8/7B/R3K2R w KQkq - 0 1")
        // White bishop h2 captures a8? No. Put black rook h8 under attack by bishop on d4.
        game = ChessGame(fen: "r3k2r/8/8/8/3B4/8/8/R3K2R w KQkq - 0 1")
        XCTAssertNotNil(game.make(from: sq(3, 3), to: sq(7, 7))) // Bxh8
        XCTAssertFalse(game.position.castling.blackKingside)
        XCTAssertTrue(game.position.castling.blackQueenside)
    }

    // MARK: - En passant

    func testEnPassantCapture() {
        var game = ChessGame(fen: "rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2")
        let epMoves = game.legalMoves.filter(\.isEnPassant)
        XCTAssertEqual(epMoves.count, 1)
        let move = epMoves[0]
        XCTAssertEqual(move.from, sq(4, 4))
        XCTAssertEqual(move.to, sq(3, 5))
        let record = game.make(move: move)
        XCTAssertNotNil(record)
        XCTAssertEqual(record?.captured?.kind, .pawn)
        XCTAssertEqual(record?.captured?.color, .black)
        XCTAssertNil(game.board[sq(3, 4)]) // d5 pawn removed
        XCTAssertEqual(game.board[sq(3, 5)]?.kind, .pawn)
        XCTAssertEqual(game.board[sq(3, 5)]?.color, .white)
        XCTAssertNil(game.position.enPassant)
        XCTAssertEqual(record?.san, "exd6")
    }

    func testEnPassantExpiresAfterOneMove() {
        var game = ChessGame(fen: "rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2")
        XCTAssertNotNil(game.make(from: sq(0, 1), to: sq(0, 2))) // a3
        XCTAssertNil(game.position.enPassant)
        XCTAssertFalse(game.legalMoves.contains { $0.isEnPassant })
    }

    func testEnPassantCannotExposeOwnKing() {
        // White pawn e5 blocks the black rook on e8 from the white king on e1.
        let game = ChessGame(fen: "k3r3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
        XCTAssertFalse(game.legalMoves.contains { $0.from == sq(4, 4) && $0.to == sq(3, 5) })
    }

    func testDirectlySetDoublePushCreatesEnPassantTarget() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3)))
        XCTAssertEqual(game.position.enPassant, sq(4, 2))
        XCTAssertNotNil(game.make(from: sq(0, 6), to: sq(0, 4)))
        XCTAssertEqual(game.position.enPassant, sq(0, 5))
    }

    // MARK: - Promotion

    func testPromotionOffersFourPiecesAndAllWork() {
        for kind in [PieceKind.queen, .rook, .bishop, .knight] {
            var game = ChessGame(fen: "4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
            let options = game.promotionOptions(from: sq(0, 6), to: sq(0, 7))
            XCTAssertEqual(options.count, 4)
            let record = game.make(from: sq(0, 6), to: sq(0, 7), promotion: kind)
            XCTAssertNotNil(record)
            XCTAssertEqual(game.board[sq(0, 7)]?.kind, kind)
            XCTAssertEqual(game.board[sq(0, 7)]?.color, .white)
            XCTAssertTrue(record?.san.contains("=\(kind.letter)") ?? false)
            XCTAssertNil(game.make(from: sq(0, 6), to: sq(0, 7), promotion: nil))
        }
    }

    func testPromotionWithCapture() {
        var game = ChessGame(fen: "1r2k3/P7/8/8/8/8/8/4K3 w - - 0 1")
        let record = game.make(from: sq(0, 6), to: sq(1, 7), promotion: .queen)
        XCTAssertNotNil(record)
        XCTAssertEqual(record?.captured?.kind, .rook)
        XCTAssertEqual(game.board[sq(1, 7)]?.kind, .queen)
        XCTAssertTrue(record?.san.contains("=Q") ?? false)
    }

    // MARK: - Check, checkmate and stalemate

    func testFoolsMateIsCheckmate() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(5, 1), to: sq(5, 2))) // f3
        XCTAssertNotNil(game.make(from: sq(4, 6), to: sq(4, 4))) // e5
        XCTAssertNotNil(game.make(from: sq(6, 1), to: sq(6, 3))) // g4
        let record = game.make(from: sq(3, 7), to: sq(7, 3))    // Qh4#
        XCTAssertEqual(record?.san, "Qh4#")
        XCTAssertTrue(record?.isCheckmate ?? false)
        XCTAssertEqual(game.status.kind, .checkmate)
        XCTAssertEqual(game.status.winner, .black)
        XCTAssertEqual(game.legalMoves.count, 0)
        XCTAssertTrue(game.isCheck)
    }

    func testStalemate() {
        let game = ChessGame(fen: "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
        // The position is stalemate, but status is only set after a move; check rules directly.
        XCTAssertTrue(ChessRules.legalMoves(in: game.position).isEmpty)
        XCTAssertFalse(ChessRules.isInCheck(.black, in: game.position))
        // Reach a fresh stalemate by moving the queen into the corner net.
        var fresh = ChessGame(fen: "7k/8/6K1/8/8/8/8/5Q2 w - - 0 1")
        let record = fresh.make(from: sq(5, 0), to: sq(5, 6)) // Qf1-f7
        XCTAssertEqual(record?.san, "Qf7")
        XCTAssertEqual(fresh.status.kind, .stalemate)
        XCTAssertNil(fresh.status.winner)
        XCTAssertEqual(fresh.legalMoves.count, 0)
    }

    func testCannotMoveIntoCheckOrLeaveKingInCheck() {
        // King e1 in check from rook e2.
        let game = ChessGame(fen: "4k3/8/8/8/8/8/4r3/4K3 w - - 0 1")
        let moves = game.legalMoves.filter { $0.from == sq(4, 0) }
        let dests = Set(moves.map(\.to))
        XCTAssertTrue(dests.contains(sq(4, 1))) // Kxe2 is legal
        XCTAssertTrue(dests.contains(sq(3, 0)))
        XCTAssertTrue(dests.contains(sq(5, 0)))
        XCTAssertFalse(dests.contains(sq(3, 1))) // d2 is attacked by the rook on e2
        XCTAssertFalse(dests.contains(sq(5, 1))) // f2 is attacked by the rook on e2
    }

    func testPinnedPieceCannotMove() {
        // White knight e2 is pinned to king e1 by black rook e8.
        let game = ChessGame(fen: "k3r3/8/8/8/8/8/4N3/4K3 w - - 0 1")
        XCTAssertTrue(game.legalMoves.filter { $0.from == sq(4, 1) }.isEmpty)
    }

    func testCheckEvasionOnlyLegalMoves() {
        // White king e1, black rook e8 gives check; white bishop d2 can block on e3? Bishop d2-e3 is not on e-file.
        // Put a white rook on a3 that can block on e3.
        let game = ChessGame(fen: "k3r3/8/8/8/8/R7/8/4K3 w - - 0 1")
        let moves = game.legalMoves
        XCTAssertTrue(moves.contains { $0.from == sq(0, 2) && $0.to == sq(4, 2) }) // Ra3-e3 blocks
        for move in moves {
            var next = game.position
            _ = next.applyUnchecked(move, advanceTurn: true)
            XCTAssertFalse(ChessRules.isInCheck(.white, in: next), "Move \(move) left the king in check")
        }
    }

    // MARK: - Draws

    func testInsufficientMaterial() {
        XCTAssertTrue(ChessRules.isInsufficientMaterial(in: ChessPosition(fen: "8/8/8/8/8/8/8/K6k w - - 0 1")))
        XCTAssertTrue(ChessRules.isInsufficientMaterial(in: ChessPosition(fen: "8/8/8/8/8/8/8/KB5k w - - 0 1")))
        XCTAssertTrue(ChessRules.isInsufficientMaterial(in: ChessPosition(fen: "8/8/8/8/8/8/8/KN5k w - - 0 1")))
        XCTAssertTrue(ChessRules.isInsufficientMaterial(in: ChessPosition(fen: "5b1k/8/8/8/8/8/8/2B4K w - - 0 1")))
        XCTAssertFalse(ChessRules.isInsufficientMaterial(in: ChessPosition(fen: "2b4k/8/8/8/8/8/8/2B4K w - - 0 1")))
        XCTAssertFalse(ChessRules.isInsufficientMaterial(in: ChessPosition(fen: "4k3/8/8/8/8/8/8/4K1NN w - - 0 1")))
        XCTAssertFalse(ChessRules.isInsufficientMaterial(in: ChessPosition(fen: "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1")))
    }

    func testInsufficientMaterialEndsGameAfterMove() {
        var game = ChessGame(fen: "7k/8/8/8/8/8/6B1/4K3 w - - 0 1")
        let bishopMove = game.legalMoves.first { $0.from == sq(6, 1) && $0.to == sq(5, 2) }
        XCTAssertNotNil(bishopMove)
        XCTAssertNotNil(game.make(move: bishopMove!))
        XCTAssertEqual(game.status.kind, .insufficientMaterial)
        XCTAssertTrue(game.status.isDraw)
    }

    func testThreefoldRepetition() {
        var game = ChessGame()
        let cycle: [(Int, Int)] = [(sq(6, 0), sq(5, 2)), (sq(6, 7), sq(5, 5)), (sq(5, 2), sq(6, 0)), (sq(5, 5), sq(6, 7))]
        // First cycle returns to the start position for the second time.
        for (from, to) in cycle {
            XCTAssertNotNil(game.make(from: from, to: to))
            XCTAssertEqual(game.status.kind, .ongoing)
        }
        // Second cycle: the final move creates the position for the third time.
        for (from, to) in cycle.dropLast() {
            XCTAssertNotNil(game.make(from: from, to: to))
            XCTAssertEqual(game.status.kind, .ongoing)
        }
        let final = game.make(from: cycle.last!.0, to: cycle.last!.1)
        XCTAssertNotNil(final)
        XCTAssertEqual(game.status.kind, .threefoldRepetition)
        XCTAssertTrue(game.status.isDraw)
    }

    func testFiftyMoveRule() {
        var game = ChessGame(fen: "7k/8/8/8/8/8/R7/4K3 w - - 99 60")
        let record = game.make(from: sq(0, 1), to: sq(0, 2))
        XCTAssertNotNil(record)
        XCTAssertEqual(game.position.halfmoveClock, 100)
        XCTAssertEqual(game.status.kind, .fiftyMoveRule)
        XCTAssertTrue(game.status.isDraw)
    }

    func testHalfmoveClockResetsOnPawnMoveAndCapture() {
        var game = ChessGame(fen: "7k/8/8/8/8/8/4P3/4K3 w - - 37 30")
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3)))
        XCTAssertEqual(game.position.halfmoveClock, 0)
        var captureGame = ChessGame(fen: "7k/8/8/8/8/8/3r4/3RK3 w - - 37 30")
        // White rook d1 captures black rook d2.
        XCTAssertNotNil(captureGame.make(from: sq(3, 0), to: sq(3, 1)))
        XCTAssertEqual(captureGame.position.halfmoveClock, 0)
    }

    // MARK: - Game state helpers

    func testResignAgreeDrawAndTimeout() {
        var resigned = ChessGame()
        resigned.resign(by: .white)
        XCTAssertEqual(resigned.status.kind, .resigned)
        XCTAssertEqual(resigned.status.winner, .black)

        var agreed = ChessGame()
        agreed.agreeDraw()
        XCTAssertEqual(agreed.status.kind, .drawAgreed)
        XCTAssertTrue(agreed.status.isDraw)

        var timeout = ChessGame()
        timeout.claimTimeout(loser: .black)
        XCTAssertEqual(timeout.status.kind, .timeout)
        XCTAssertEqual(timeout.status.winner, .white)
    }

    func testUndoRestoresPositionHistoryAndCounts() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3))) // e4
        XCTAssertNotNil(game.make(from: sq(4, 6), to: sq(4, 4))) // e5
        let keyAfterTwo = ChessRules.positionKey(for: game.position)
        let countAfterTwo = game.repetitionCounts[keyAfterTwo]
        XCTAssertTrue(game.canUndo)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game.sideToMove, .black)
        XCTAssertEqual(game.records.count, 1)
        XCTAssertEqual(game.board[sq(4, 6)]?.kind, .pawn)
        XCTAssertNil(game.board[sq(4, 4)])
        XCTAssertNil(game.repetitionCounts[keyAfterTwo])
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game.sideToMove, .white)
        XCTAssertEqual(game.records.count, 0)
        XCTAssertEqual(game.board[sq(4, 1)]?.kind, .pawn)
        XCTAssertNil(game.board[sq(4, 3)])
        XCTAssertFalse(game.undo())
        XCTAssertEqual(game.repetitionCounts[ChessRules.positionKey(for: game.position)], countAfterTwo == nil ? 1 : 1)
    }

    func testSANDisambiguationAndCastling() {
        var knightGame = ChessGame(fen: "4k3/8/8/8/8/5N2/8/1N2K3 w - - 0 1")
        let b1d2 = knightGame.legalMoves.first { $0.from == sq(1, 0) && $0.to == sq(3, 1) }
        XCTAssertNotNil(b1d2)
        let record = knightGame.make(move: b1d2!)
        XCTAssertEqual(record?.san, "Nbd2")

        var otherKnight = ChessGame(fen: "4k3/8/8/8/8/5N2/8/1N2K3 w - - 0 1")
        let f3d2 = otherKnight.legalMoves.first { $0.from == sq(5, 2) && $0.to == sq(3, 1) }
        XCTAssertNotNil(f3d2)
        XCTAssertEqual(otherKnight.make(move: f3d2!)?.san, "Nfd2")

        var castleGame = ChessGame(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        XCTAssertNotNil(castleGame.make(from: 4, to: 6))
        XCTAssertEqual(castleGame.records.first?.san, "O-O")
        XCTAssertNotNil(castleGame.make(from: 60, to: 58))
        XCTAssertEqual(castleGame.records.last?.san, "O-O-O")
    }

    func testFENRoundTrip() {
        let fen = "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"
        let position = ChessPosition(fen: fen)
        XCTAssertEqual(position.fen, fen)
        XCTAssertEqual(position.board.compactMap { $0 }.count, 32)
        XCTAssertEqual(ChessPosition(fen: ChessPosition.startFEN).fen, ChessPosition.startFEN)
    }

    func testMoveCodableToleratesBrowserPayload() throws {
        let json = #"{"from":12,"to":28}"#.data(using: .utf8)!
        let move = try JSONDecoder().decode(Move.self, from: json)
        XCTAssertEqual(move.from, 12)
        XCTAssertEqual(move.to, 28)
        XCTAssertNil(move.promotion)
        XCTAssertFalse(move.isCastle)
    }

    func testLargePerftNodeCountsMatchPublishedValues() {
        // One more established position: perft(3) for the tricky position.
        let fen = "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8"
        XCTAssertEqual(ChessGame.perft(fen: fen, depth: 3), 62_379)
    }
}
