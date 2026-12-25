import XCTest
@testable import PocketChess

final class NearbyServiceTests: XCTestCase {
    func testServiceNameIsValidForWiFiAware() {
        let name = NearbyService.serviceName
        XCTAssertEqual(name, "_pocketchess._tcp")
        XCTAssertTrue(name.hasPrefix("_"))
        XCTAssertTrue(name.hasSuffix("._tcp"))
        let component = String(name.dropFirst().dropLast("._tcp".count))
        XCTAssertFalse(component.isEmpty)
        XCTAssertLessThanOrEqual(component.count, 15)
        XCTAssertTrue(component.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" })
        XCTAssertFalse(component.hasPrefix("-"))
        XCTAssertFalse(component.hasSuffix("-"))
    }

    func testEntitlementsFileDeclaresWiFiAwarePublishAndSubscribe() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("Config/PocketChess.entitlements")
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any])
        let values = try XCTUnwrap(plist["com.apple.developer.wifi-aware"] as? [String])
        XCTAssertTrue(values.contains("Publish"))
        XCTAssertTrue(values.contains("Subscribe"))
    }

    @MainActor
    func testDirectMatchIsUnavailableOnSimulator() {
        // The simulator has no Wi-Fi Aware radio, so Direct Match must stay off there.
        XCTAssertFalse(NearbyLinkFactory.isSupported)
        XCTAssertNil(NearbyLinkFactory.makeHost())
        XCTAssertNil(NearbyLinkFactory.makeGuest())
    }

    func testNearbyClientMessageRoundTripsWithoutRoom() {
        let message = ClientMessage.nearby("move", from: sq(4, 6), to: sq(4, 4), promotion: "queen")
        let text = WireCodec.encodeString(message)
        let decoded = WireCodec.decode(ClientMessage.self, from: text)
        XCTAssertEqual(decoded?.type, "move")
        XCTAssertNil(decoded?.room)
        XCTAssertEqual(decoded?.from, sq(4, 6))
        XCTAssertEqual(decoded?.to, sq(4, 4))
        XCTAssertEqual(decoded?.promotion, "queen")

        let join = WireCodec.encodeString(ClientMessage.nearby("join"))
        XCTAssertEqual(WireCodec.decode(ClientMessage.self, from: join)?.type, "join")
    }
}

final class NearbyGuestGameTests: XCTestCase {
    private let deck = ["king_royal_shield", "rook_cannon", "rook_castle_wall", "queen_sniper", "bishop_portal", "pawn_pawn_rush"]

    private func standardSnapshot(game: ChessGame, revision: Int = 1, drawOfferBy: ChessColor? = nil) -> MatchSnapshot {
        let clock = SnapshotClock(enabled: true, whiteMs: 600_000, blackMs: 600_000, running: game.sideToMove)
        return SnapshotBuilder.standard(game: game, room: "TEST", revision: revision, gameNumber: 1, clock: clock,
                                        drawOfferBy: drawOfferBy, opponentConnected: true, whiteName: "Host (iPhone)",
                                        blackName: "Guest (iPhone)",
                                        theme: SnapshotTheme(board: "walnut", piece: "gilded"), soundEnabled: true)
    }

    private func powerSnapshot(game: PowerChessGame, revision: Int = 1) -> MatchSnapshot {
        let clock = SnapshotClock(enabled: true, whiteMs: 600_000, blackMs: 600_000, running: game.sideToMove)
        return SnapshotBuilder.power(game: game, room: "TEST", revision: revision, gameNumber: 1, clock: clock,
                                     drawOfferBy: nil, opponentConnected: true, whiteName: "Host (iPhone)",
                                     blackName: "Guest (iPhone)",
                                     theme: SnapshotTheme(board: "walnut", piece: "gilded"), soundEnabled: true)
    }

    func testGuestSelectsAndMovesBlackPiece() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3))) // 1. e4
        var state = NearbyGuestGame()
        state.apply(standardSnapshot(game: game))
        XCTAssertEqual(state.orientation, .black)
        XCTAssertTrue(state.isMyTurn)

        // An empty square cannot be selected.
        XCTAssertNil(state.tap(sq(0, 4)))
        XCTAssertNil(state.selectedSquare)

        // Select e7, then move to e5.
        XCTAssertNil(state.tap(sq(4, 6)))
        XCTAssertEqual(state.selectedSquare, sq(4, 6))
        XCTAssertTrue(state.legalTargets.contains { $0.to == sq(4, 4) })
        let move = state.tap(sq(4, 4))
        XCTAssertEqual(move?.type, "move")
        XCTAssertNil(move?.room)
        XCTAssertEqual(move?.from, sq(4, 6))
        XCTAssertEqual(move?.to, sq(4, 4))
        XCTAssertNil(move?.promotion)
        XCTAssertNil(state.selectedSquare)
        XCTAssertTrue(state.legalTargets.isEmpty)
    }

    func testGuestCannotMoveOnWhiteTurn() {
        let game = ChessGame()
        var state = NearbyGuestGame()
        state.apply(standardSnapshot(game: game))
        XCTAssertFalse(state.isMyTurn)
        XCTAssertNil(state.tap(sq(4, 6)))
        XCTAssertNil(state.selectedSquare)
        XCTAssertNil(state.tap(sq(4, 4)))
        XCTAssertNil(state.selectedSquare)
    }

    func testTappingSelectedSquareAgainClearsSelectionAndInvalidTargetKeepsIt() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3)))
        var state = NearbyGuestGame()
        state.apply(standardSnapshot(game: game))
        XCTAssertNil(state.tap(sq(4, 6)))
        XCTAssertEqual(state.selectedSquare, sq(4, 6))
        XCTAssertNil(state.tap(sq(4, 6)))
        XCTAssertNil(state.selectedSquare)
        XCTAssertTrue(state.legalTargets.isEmpty)

        XCTAssertNil(state.tap(sq(4, 6)))
        XCTAssertNil(state.tap(sq(0, 0)))
        XCTAssertEqual(state.selectedSquare, sq(4, 6))
        XCTAssertFalse(state.legalTargets.contains { $0.to == sq(0, 0) })
    }

    func testFlipRotatesOrientation() {
        var state = NearbyGuestGame()
        XCTAssertEqual(state.orientation, .black)
        state.toggleFlip()
        XCTAssertEqual(state.orientation, .white)
        state.toggleFlip()
        XCTAssertEqual(state.orientation, .black)
    }

    func testNewSnapshotKeepsLegalSelectionButDropsStaleSelection() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3)))
        var state = NearbyGuestGame()
        state.apply(standardSnapshot(game: game, revision: 1))
        XCTAssertNil(state.tap(sq(4, 6))) // select e7
        XCTAssertEqual(state.selectedSquare, sq(4, 6))
        // A clock-only snapshot still lists the same legal moves.
        XCTAssertNotNil(game.make(from: sq(4, 6), to: sq(4, 4)))
        // Pretend the host did not see our move yet: a white-turn snapshot clears selection.
        let whiteTurn = standardSnapshot(game: game, revision: 2)
        state.apply(whiteTurn)
        XCTAssertNil(state.selectedSquare)
        XCTAssertTrue(state.legalTargets.isEmpty)
    }

    func testPromotionOffersFourChoicesAndSendsChosenPiece() throws {
        var game = ChessGame()
        let moves: [(Int, Int)] = [
            (sq(7, 1), sq(7, 3)), // 1. h4
            (sq(6, 6), sq(6, 4)), // 1... g5
            (sq(0, 1), sq(0, 2)), // 2. a3
            (sq(6, 4), sq(7, 3)), // 2... gxh4
            (sq(0, 2), sq(0, 3)), // 3. a4
            (sq(7, 3), sq(7, 2)), // 3... h3
            (sq(0, 3), sq(0, 4)), // 4. a5
            (sq(7, 2), sq(7, 1)), // 4... h2
            (sq(0, 4), sq(0, 5))  // 5. a6
        ]
        for (from, to) in moves {
            XCTAssertNotNil(game.make(from: from, to: to), "\(from) -> \(to)")
        }
        XCTAssertEqual(game.sideToMove, .black)
        let promotions = game.legalMoves.filter { $0.from == sq(7, 1) && $0.to == sq(6, 0) }
        XCTAssertEqual(promotions.count, 4)
        XCTAssertTrue(promotions.allSatisfy { $0.promotion != nil })

        var state = NearbyGuestGame()
        state.apply(standardSnapshot(game: game))
        XCTAssertNil(state.tap(sq(7, 1))) // select h2 pawn
        XCTAssertEqual(state.selectedSquare, sq(7, 1))
        XCTAssertNil(state.tap(sq(6, 0))) // opens the promotion picker, sends nothing yet
        XCTAssertTrue(state.showPromotion)
        XCTAssertEqual(state.promotionChoices.count, 4)
        XCTAssertEqual(state.selectedSquare, sq(7, 1))
        // Board taps are ignored while the picker is open.
        XCTAssertNil(state.tap(sq(0, 7)))

        let message = state.choosePromotion(.knight)
        XCTAssertEqual(message?.type, "move")
        XCTAssertEqual(message?.from, sq(7, 1))
        XCTAssertEqual(message?.to, sq(6, 0))
        XCTAssertEqual(message?.promotion, PieceKind.knight.rawValue)
        XCTAssertFalse(state.showPromotion)
        XCTAssertNil(state.selectedSquare)
        XCTAssertTrue(state.legalTargets.isEmpty)
        XCTAssertNil(state.choosePromotion(.queen)) // nothing left to choose
    }

    func testCancelPromotionKeepsSelection() {
        var game = ChessGame()
        let moves: [(Int, Int)] = [
            (sq(7, 1), sq(7, 3)), (sq(6, 6), sq(6, 4)),
            (sq(0, 1), sq(0, 2)), (sq(6, 4), sq(7, 3)),
            (sq(0, 2), sq(0, 3)), (sq(7, 3), sq(7, 2)),
            (sq(0, 3), sq(0, 4)), (sq(7, 2), sq(7, 1)),
            (sq(0, 4), sq(0, 5))
        ]
        for (from, to) in moves { XCTAssertNotNil(game.make(from: from, to: to)) }
        var state = NearbyGuestGame()
        state.apply(standardSnapshot(game: game))
        XCTAssertNil(state.tap(sq(7, 1)))
        XCTAssertNil(state.tap(sq(6, 0)))
        XCTAssertTrue(state.showPromotion)
        state.cancelPromotion()
        XCTAssertFalse(state.showPromotion)
        XCTAssertEqual(state.selectedSquare, sq(7, 1))
        let move = state.tap(sq(6, 0))
        XCTAssertNil(move) // opens the picker again instead of moving a pawn
        XCTAssertTrue(state.showPromotion)
    }

    func testDrawOffersAndResignation() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3)))
        var state = NearbyGuestGame()
        state.apply(standardSnapshot(game: game, drawOfferBy: .white))
        XCTAssertEqual(state.acceptDraw()?.type, "acceptDraw")
        XCTAssertEqual(state.declineDraw()?.type, "declineDraw")
        XCTAssertNil(state.offerDraw()) // must answer the host's offer first

        state.apply(standardSnapshot(game: game, revision: 2, drawOfferBy: nil))
        XCTAssertEqual(state.offerDraw()?.type, "offerDraw")
        XCTAssertNil(state.acceptDraw())
        XCTAssertNil(state.declineDraw())

        state.apply(standardSnapshot(game: game, revision: 3, drawOfferBy: .black))
        XCTAssertEqual(state.offerDraw()?.type, "offerDraw") // host ignores a repeated offer
        XCTAssertEqual(state.resign()?.type, "resign")

        // A finished game accepts no further actions.
        var over = standardSnapshot(game: game, revision: 4)
        over.status = SnapshotStatus(kind: "checkmate", winner: "white", reason: "checkmate",
                                     headline: "White wins", detail: "Checkmate", isOver: true, title: "Checkmate")
        state.apply(over)
        XCTAssertFalse(state.isMyTurn)
        XCTAssertNil(state.offerDraw())
        XCTAssertNil(state.acceptDraw())
        XCTAssertNil(state.declineDraw())
        XCTAssertNil(state.resign())
        XCTAssertNil(state.tap(sq(4, 6)))
    }

    func testPowerCardShieldFlow() throws {
        var game = PowerChessGame(whiteDeck: deck, blackDeck: deck, fen: ChessPosition.startFEN)
        _ = try game.makeMove(from: sq(4, 1), to: sq(4, 3)) // 1. e4
        var state = NearbyGuestGame()
        state.apply(powerSnapshot(game: game))
        XCTAssertTrue(state.isMyTurn)
        XCTAssertEqual(state.myHand.count, 6)

        let begin = state.beginCard("king_royal_shield")
        XCTAssertEqual(begin?.type, "beginCard")
        XCTAssertEqual(begin?.cardID, "king_royal_shield")
        XCTAssertNil(state.beginCard("not_a_card"))

        try game.beginCard("king_royal_shield")
        state.apply(powerSnapshot(game: game, revision: 2))
        XCTAssertEqual(state.snapshot?.hands?.black.first(where: { $0.cardID == "king_royal_shield" })?.used, true)
        XCTAssertNil(state.beginCard("king_royal_shield")) // used cards stay disabled
        XCTAssertFalse(state.isMyTurn) // White moves next
    }

    func testPowerCardTargetingSendsInputSquare() throws {
        var game = PowerChessGame(whiteDeck: deck, blackDeck: deck, fen: ChessPosition.startFEN)
        _ = try game.makeMove(from: sq(4, 1), to: sq(4, 3)) // 1. e4
        var state = NearbyGuestGame()
        state.apply(powerSnapshot(game: game))
        XCTAssertEqual(state.beginCard("rook_cannon")?.cardID, "rook_cannon")
        try game.beginCard("rook_cannon")
        state.apply(powerSnapshot(game: game, revision: 2))
        let pending = try XCTUnwrap(state.snapshot?.pending)
        XCTAssertEqual(pending.actor, .black)
        XCTAssertEqual(pending.cardID, "rook_cannon")
        XCTAssertFalse(state.isMyTurn)
        XCTAssertNil(state.beginCard("king_royal_shield")) // a card is already in play

        let target = try XCTUnwrap(pending.validSquares.first)
        let message = state.tap(target)
        XCTAssertEqual(message?.type, "inputSquare")
        XCTAssertEqual(message?.square, target)
        XCTAssertNil(state.tap(-1))
    }

    func testPowerPromptOptionsFinishAndCancel() throws {
        var game = PowerChessGame(whiteDeck: deck, blackDeck: deck, fen: ChessPosition.startFEN)
        _ = try game.makeMove(from: sq(4, 1), to: sq(4, 3))
        var snapshot = powerSnapshot(game: game)
        snapshot.pending = SnapshotPending(cardID: "queen_chaos_move", actor: .black, step: 0, prompt: "Pick a square",
                                           validSquares: [sq(4, 4)], options: ["opt_a", "opt_b"],
                                           optionLabels: ["Option A", "Option B"], allowsFinish: true,
                                           origin: nil, firstTarget: nil)
        var state = NearbyGuestGame()
        state.apply(snapshot)
        XCTAssertEqual(state.inputChoice("opt_a")?.type, "inputChoice")
        XCTAssertEqual(state.inputChoice("opt_a")?.choice, "opt_a")
        XCTAssertNil(state.inputChoice("missing"))
        XCTAssertEqual(state.finishCard()?.type, "finishCard")
        XCTAssertEqual(state.cancelCard()?.type, "cancelCard")
        XCTAssertEqual(state.tap(sq(4, 4))?.type, "inputSquare")

        // A white pending card blocks the guest from acting until White finishes.
        snapshot.pending = SnapshotPending(cardID: "rook_castle_wall", actor: .white, step: 0, prompt: "White picks",
                                           validSquares: [sq(4, 4)], options: [], optionLabels: [],
                                           allowsFinish: false, origin: nil, firstTarget: nil)
        state.apply(snapshot)
        XCTAssertNil(state.tap(sq(4, 4)))
        XCTAssertNil(state.tap(sq(4, 6)))
        XCTAssertNil(state.inputChoice("opt_a"))
        XCTAssertNil(state.finishCard())
        XCTAssertNil(state.cancelCard())
    }
}

@MainActor
final class NearbySessionTests: XCTestCase {
    func testDirectMatchSetupNavigationOnUnsupportedDevice() {
        let session = GameSession()
        session.openNearbySetup()
        XCTAssertEqual(session.screen, .nearbySetup)
        XCTAssertFalse(session.nearbySupported)
        XCTAssertFalse(session.isNearbyHost)
        XCTAssertEqual(session.guestDisplayName, "Guest (Safari)")

        // Starting Direct Match on a device without Wi-Fi Aware does nothing but explain why.
        session.startDirectHosting(mode: .standard)
        XCTAssertEqual(session.screen, .nearbySetup)
        XCTAssertFalse(session.isOnline)
        XCTAssertNotNil(session.statusMessage)

        session.backToMenu()
        XCTAssertEqual(session.screen, .menu)
        XCTAssertNil(session.standardGame)

        session.openNearbySetup()
        session.startNearbyGuest()
        XCTAssertEqual(session.screen, .nearbySetup)

        session.openNearbySetup()
        session.leaveNearby()
        XCTAssertEqual(session.screen, .menu)
    }

    func testGuestLobbyReportsMissingSupportOnSimulator() {
        let session = GameSession()
        session.startNearbyGuest()
        // On the simulator there is no Wi-Fi Aware radio, so the guest screen stays closed.
        XCTAssertEqual(session.screen, .menu)
        let controller = NearbyGuestController()
        controller.start()
        XCTAssertFalse(controller.isSupported)
        XCTAssertNotNil(controller.unsupportedReason)
        if case .failed = controller.linkState {
            // expected
        } else {
            XCTFail("Unsupported devices must show a failed link state")
        }
        controller.leave()
        XCTAssertNil(controller.unsupportedReason)
        XCTAssertEqual(controller.linkState, .idle)
    }
}
