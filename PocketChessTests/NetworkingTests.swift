import XCTest
@testable import PocketChess

final class WebSocketCodecTests: XCTestCase {
    func testAcceptKeyMatchesRFC6455Example() {
        XCTAssertEqual(WebSocketCodec.acceptKey(for: "dGhlIHNhbXBsZSBub25jZQ=="), "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
    }

    func testTextFrameRoundTripForShortAndExtendedPayloads() {
        for length in [0, 5, 125, 126, 300, 70_000] {
            let text = String(repeating: "a", count: length)
            let frame = WebSocketCodec.textFrame(text)
            var buffer = frame
            let decoded = WebSocketCodec.decodeOne(from: &buffer)
            XCTAssertEqual(decoded?.opcode, 0x1)
            XCTAssertEqual(decoded?.fin, true)
            XCTAssertEqual(decoded?.text, text, "length \(length)")
            XCTAssertTrue(buffer.isEmpty, "length \(length)")
        }
    }

    func testMaskedClientFramesAreUnmaskedAndIncompleteFramesWait() {
        let payload = Data("{\"type\":\"move\",\"from\":12,\"to\":28}".utf8)
        let masked = WebSocketCodec.maskedFrame(opcode: 0x1, payload: payload)
        var buffer = Data()
        // Feed the frame one byte at a time: decode must return nil until it is complete.
        for (index, byte) in masked.enumerated() {
            buffer.append(byte)
            if index < masked.count - 1 {
                XCTAssertNil(WebSocketCodec.decodeOne(from: &buffer), "byte \(index)")
            }
        }
        let decoded = WebSocketCodec.decodeOne(from: &buffer)
        XCTAssertEqual(decoded?.opcode, 0x1)
        XCTAssertEqual(decoded?.payload, payload)
        XCTAssertTrue(buffer.isEmpty)
    }

    func testTwoFramesInOneBufferAreDecodedInOrder() {
        var buffer = WebSocketCodec.maskedFrame(opcode: 0x1, payload: Data("one".utf8))
        buffer.append(WebSocketCodec.maskedFrame(opcode: 0x1, payload: Data("two".utf8)))
        let first = WebSocketCodec.decodeOne(from: &buffer)
        let second = WebSocketCodec.decodeOne(from: &buffer)
        XCTAssertEqual(first?.text, "one")
        XCTAssertEqual(second?.text, "two")
        XCTAssertNil(WebSocketCodec.decodeOne(from: &buffer))
        XCTAssertTrue(buffer.isEmpty)
    }

    func testCloseAndPongFrames() {
        var close = WebSocketCodec.closeFrame(code: 1000)
        let decodedClose = WebSocketCodec.decodeOne(from: &close)
        XCTAssertEqual(decodedClose?.opcode, 0x8)
        XCTAssertTrue(decodedClose?.isClose ?? false)
        XCTAssertEqual(decodedClose?.payload.count, 2)

        let pong = WebSocketCodec.pongFrame(Data("hi".utf8))
        var pongBuffer = pong
        let decodedPong = WebSocketCodec.decodeOne(from: &pongBuffer)
        XCTAssertEqual(decodedPong?.opcode, 0xA)
        XCTAssertTrue(decodedPong?.isPong ?? false)
        XCTAssertEqual(decodedPong?.payload, Data("hi".utf8))
    }
}

final class HTTPAndStaticServerTests: XCTestCase {
    func testParseRequestHeadAndUpgradeDetection() {
        let raw = "GET /join/ABCD?from=qr HTTP/1.1\r\nHost: 192.168.1.20:8080\r\nUpgrade: WebSocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n"
        let head = HTTPParser.parseHead(Data(raw.utf8))
        XCTAssertEqual(head?.method, "GET")
        XCTAssertEqual(head?.path, "/join/ABCD")
        XCTAssertEqual(head?.headers["host"], "192.168.1.20:8080")
        XCTAssertEqual(head?.isWebSocketUpgrade, true)
        XCTAssertEqual(head?.webSocketKey, "dGhlIHNhbXBsZSBub25jZQ==")

        let plain = HTTPParser.parseHead(Data("GET /assets/audio/move.wav HTTP/1.1\r\nHost: x\r\n\r\n".utf8))
        XCTAssertEqual(plain?.isWebSocketUpgrade, false)
        XCTAssertEqual(plain?.path, "/assets/audio/move.wav")

        XCTAssertNil(HTTPParser.parseHead(Data("GET / HTTP/1.1\r\nHost: x".utf8))) // no terminator yet
        XCTAssertNil(HTTPParser.parseHead(Data("\r\n\r\n".utf8)))
    }

    func testStaticRoutesAndPathTraversalProtection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("pc-web-\(UUID().uuidString)", isDirectory: true)
        let audio = root.appendingPathComponent("audio", isDirectory: true)
        try FileManager.default.createDirectory(at: audio, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("<html>guest page</html>".utf8).write(to: root.appendingPathComponent("opponent.html"))
        try Data([1, 2, 3, 4]).write(to: audio.appendingPathComponent("move.wav"))

        let index = StaticWebServer.response(forMethod: "GET", path: "/", webRoot: root)
        XCTAssertEqual(index.status, 200)
        XCTAssertEqual(index.contentType, "text/html; charset=utf-8")
        XCTAssertEqual(String(data: index.body, encoding: .utf8), "<html>guest page</html>")

        let join = StaticWebServer.response(forMethod: "GET", path: "/join/ABCD", webRoot: root)
        XCTAssertEqual(join.status, 200)
        XCTAssertEqual(join.body, index.body)

        let sound = StaticWebServer.response(forMethod: "GET", path: "/assets/audio/move.wav", webRoot: root)
        XCTAssertEqual(sound.status, 200)
        XCTAssertEqual(sound.contentType, "audio/wav")
        XCTAssertEqual(sound.body, Data([1, 2, 3, 4]))

        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/assets/audio/missing.wav", webRoot: root).status, 404)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/assets/audio/../../opponent.html", webRoot: root).status, 404)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/assets/audio/%2e%2e%2f%2e%2e%2fopponent.html", webRoot: root).status, 404)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/assets/audio/%2e%2e%5copponent.html", webRoot: root).status, 404)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/assets/secret/notes.txt", webRoot: root).status, 404)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/assets/audio/..%2f..%2fetc%2fpasswd", webRoot: root).status, 404)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/nope", webRoot: root).status, 404)
        XCTAssertEqual(StaticWebServer.response(forMethod: "POST", path: "/", webRoot: root).status, 405)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/healthz", webRoot: root).status, 200)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/favicon.ico", webRoot: root).status, 204)
        XCTAssertEqual(StaticWebServer.response(forMethod: "GET", path: "/", webRoot: nil).status, 404)
    }

    func testBundledWebAssetsContainTheOpponentClient() throws {
        let root = try XCTUnwrap(WebAssetsLocator.rootURL, "WebAssets folder is missing from the app bundle")
        let fm = FileManager.default
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("opponent.html").path))
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("audio/move.wav").path))
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("board/board_walnut.png").path))
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("pieces/piece_gilded_wK.png").path))

        let result = StaticWebServer.response(forMethod: "GET", path: "/join/TEST", webRoot: root)
        XCTAssertEqual(result.status, 200)
        let html = String(data: result.body, encoding: .utf8) ?? ""
        XCTAssertTrue(html.contains("Pocket Chess"))
        XCTAssertTrue(html.contains("WebSocket"))

        let card = StaticWebServer.response(forMethod: "GET", path: "/assets/cards/card_rook_cannon.png", webRoot: root)
        XCTAssertEqual(card.status, 200)
        XCTAssertEqual(card.contentType, "image/png")
        XCTAssertGreaterThan(card.body.count, 1000)

        let piece = StaticWebServer.response(forMethod: "GET", path: "/assets/pieces/piece_classic_bQ.png", webRoot: root)
        XCTAssertEqual(piece.status, 200)
        XCTAssertEqual(piece.contentType, "image/png")
    }
}

final class SnapshotTests: XCTestCase {
    private let theme = SnapshotTheme(board: "walnut", piece: "gilded")
    private let clock = SnapshotClock(enabled: true, whiteMs: 600_000, blackMs: 599_250, running: .black)

    func testStandardSnapshotReflectsThePosition() {
        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3)))
        let snapshot = SnapshotBuilder.standard(game: game, room: "ABCD", revision: 3, gameNumber: 1, clock: clock,
                                                drawOfferBy: nil, opponentConnected: true, whiteName: "Host (iPhone)",
                                                blackName: "Guest (Safari)", theme: theme, soundEnabled: true)
        XCTAssertEqual(snapshot.protocolVersion, 1)
        XCTAssertEqual(snapshot.room, "ABCD")
        XCTAssertEqual(snapshot.mode, .standard)
        XCTAssertEqual(snapshot.revision, 3)
        XCTAssertEqual(snapshot.board.count, 64)
        XCTAssertEqual(snapshot.board[sq(4, 3)], "wP")
        XCTAssertNil(snapshot.board[sq(4, 1)])
        XCTAssertEqual(snapshot.board[sq(4, 7)], "bK")
        XCTAssertEqual(snapshot.board[sq(0, 0)], "wR")
        XCTAssertEqual(snapshot.sideToMove, .black)
        XCTAssertFalse(snapshot.status.isOver)
        XCTAssertEqual(snapshot.legalMoves.count, 20)
        XCTAssertEqual(snapshot.lastMove, SnapshotMove(from: sq(4, 1), to: sq(4, 3)))
        XCTAssertNil(snapshot.checkedKingSquare)
        XCTAssertEqual(snapshot.events.count, 1)
        XCTAssertEqual(snapshot.events.first?.notation, "e4")
        XCTAssertEqual(snapshot.events.first?.color, .white)
        XCTAssertEqual(snapshot.events.first?.isCard, false)
        XCTAssertTrue(snapshot.captured.white.isEmpty)
        XCTAssertTrue(snapshot.captured.black.isEmpty)
        XCTAssertNil(snapshot.hands)
        XCTAssertNil(snapshot.pending)
        XCTAssertNil(snapshot.effects)
        XCTAssertEqual(snapshot.clock, clock)
        XCTAssertEqual(snapshot.clock.running, .black)
        XCTAssertNil(snapshot.drawOfferBy)
        XCTAssertTrue(snapshot.opponentConnected)
        XCTAssertFalse(snapshot.soundEnabled == false)

        let json = WireCodec.snapshotMessage(snapshot)
        XCTAssertTrue(json.contains("\"type\":\"snapshot\""))
        let envelope = WireCodec.decode(ServerEnvelope.self, from: json)
        XCTAssertEqual(envelope?.type, "snapshot")
        XCTAssertEqual(envelope?.snapshot?.room, "ABCD")
        XCTAssertEqual(envelope?.snapshot?.lastMove?.to, sq(4, 3))
        XCTAssertEqual(envelope?.snapshot?.events.first?.notation, "e4")
    }

    func testPowerSnapshotIncludesHandsPendingAndEffects() throws {
        var game = PowerChessGame(whiteDeck: ["rook_castle_wall"], blackDeck: ["queen_sniper"], fen: ChessPosition.startFEN)
        try game.beginCard("rook_castle_wall")
        let start = try XCTUnwrap(game.pending?.validSquares.first)
        var snapshot = SnapshotBuilder.power(game: game, room: "WXYZ", revision: 5, gameNumber: 2, clock: clock,
                                             drawOfferBy: .white, opponentConnected: true, whiteName: "Host",
                                             blackName: "Guest", theme: theme, soundEnabled: false)
        XCTAssertEqual(snapshot.mode, .power)
        XCTAssertEqual(snapshot.hands?.white.count, 1)
        XCTAssertEqual(snapshot.hands?.white.first?.cardID, "rook_castle_wall")
        XCTAssertEqual(snapshot.hands?.white.first?.used, false)
        XCTAssertEqual(snapshot.hands?.black.first?.cardID, "queen_sniper")
        XCTAssertEqual(snapshot.pending?.cardID, "rook_castle_wall")
        XCTAssertEqual(snapshot.pending?.actor, .white)
        XCTAssertEqual(snapshot.pending?.validSquares.first, start)
        XCTAssertTrue(snapshot.legalMoves.isEmpty)
        XCTAssertEqual(snapshot.effects?.walls, [])
        XCTAssertEqual(snapshot.drawOfferBy, .white)

        // Complete a one-square wall at the first legal start square.
        try game.inputSquare(start)
        snapshot = SnapshotBuilder.power(game: game, room: "WXYZ", revision: 6, gameNumber: 2, clock: clock,
                                         drawOfferBy: nil, opponentConnected: true, whiteName: "Host",
                                         blackName: "Guest", theme: theme, soundEnabled: true)
        XCTAssertEqual(snapshot.pending?.step, 1)
        XCTAssertEqual(snapshot.pending?.cardID, "rook_castle_wall")
        try game.inputSquare(start)
        snapshot = SnapshotBuilder.power(game: game, room: "WXYZ", revision: 7, gameNumber: 2, clock: clock,
                                         drawOfferBy: nil, opponentConnected: true, whiteName: "Host",
                                         blackName: "Guest", theme: theme, soundEnabled: true)
        XCTAssertNil(snapshot.pending)
        XCTAssertEqual(snapshot.hands?.white.first?.used, true)
        XCTAssertEqual(snapshot.effects?.walls, [start])
        XCTAssertEqual(snapshot.sideToMove, .black)
        XCTAssertFalse(snapshot.legalMoves.isEmpty)
        XCTAssertEqual(snapshot.board[start], nil)
        let cardEvent = try XCTUnwrap(snapshot.events.last)
        XCTAssertEqual(cardEvent.isCard, true)
        XCTAssertEqual(cardEvent.cardID, "rook_castle_wall")
        XCTAssertEqual(cardEvent.color, .white)

        let decoded = WireCodec.decode(MatchSnapshot.self, from: WireCodec.encodeString(snapshot))
        XCTAssertEqual(decoded?.effects?.walls, [start])
        XCTAssertEqual(decoded?.hands?.white.first?.cardID, "rook_castle_wall")
    }

    func testClientMessagesDecodeAndEncode() {
        let move = WireCodec.decode(ClientMessage.self, from: "{\"type\":\"move\",\"from\":12,\"to\":28,\"promotion\":\"queen\"}")
        XCTAssertEqual(move?.type, "move")
        XCTAssertEqual(move?.from, 12)
        XCTAssertEqual(move?.to, 28)
        XCTAssertEqual(move?.promotion, "queen")

        let join = WireCodec.decode(ClientMessage.self, from: "{\"type\":\"join\",\"room\":\"ABCD\"}")
        XCTAssertEqual(join?.type, "join")
        XCTAssertEqual(join?.room, "ABCD")

        let card = WireCodec.decode(ClientMessage.self, from: "{\"type\":\"beginCard\",\"cardID\":\"rook_cannon\"}")
        XCTAssertEqual(card?.cardID, "rook_cannon")

        let encoded = WireCodec.clientMessage(type: "inputSquare", square: 36)
        let decoded = WireCodec.decode(ClientMessage.self, from: encoded)
        XCTAssertEqual(decoded?.type, "inputSquare")
        XCTAssertEqual(decoded?.square, 36)

        XCTAssertNil(WireCodec.decode(ClientMessage.self, from: "not json"))
    }

    func testNetworkHelpers() {
        let ipv6 = NetworkAddress(interface: "en0", address: "fd00::1234", family: "IPv6")
        XCTAssertEqual(NetworkInfo.joinURL(for: ipv6, port: 8080, room: "ABCD"), "http://[fd00::1234]:8080/join/ABCD")
        XCTAssertEqual(ipv6.shortLabel, "Wi-Fi IPv6")
        let ipv4 = NetworkAddress(interface: "en0", address: "192.168.1.23", family: "IPv4")
        XCTAssertEqual(NetworkInfo.joinURL(for: ipv4, port: 8081, room: "WXYZ"), "http://192.168.1.23:8081/join/WXYZ")
        XCTAssertFalse(ipv4.isLikelyHotspot)
        XCTAssertEqual(ipv4.shortLabel, "Wi-Fi")
        let hotspot = NetworkAddress(interface: "bridge100", address: "172.20.10.1", family: "IPv4")
        XCTAssertTrue(hotspot.isLikelyHotspot)
        XCTAssertEqual(hotspot.shortLabel, "Hotspot")
        // iOS 18 hotspots sometimes need a link-local IPv6 link with an en0 zone.
        let linkLocal = NetworkAddress(interface: "bridge100", address: "fe80::1c2d", family: "IPv6")
        XCTAssertTrue(linkLocal.isLikelyHotspot)
        XCTAssertTrue(linkLocal.isLinkLocal)
        XCTAssertEqual(linkLocal.urlHost, "[fe80::1c2d%25en0]")
        XCTAssertEqual(NetworkInfo.joinURL(for: linkLocal, port: 8080, room: "ABCD"),
                       "http://[fe80::1c2d%25en0]:8080/join/ABCD")
        XCTAssertEqual(linkLocal.shortLabel, "Hotspot IPv6 link")

        XCTAssertEqual(LocalNetworkPermission.serviceType, "_pocketchess._tcp")
        XCTAssertEqual(LocalNetworkPermission.policyDeniedCode, -65_570)

        XCTAssertEqual(NetworkInfo.wifiQRPayload(ssid: "Home Wi-Fi", password: "secret123"),
                       "WIFI:T:WPA;S:Home Wi-Fi;P:secret123;;")
        let escaped = NetworkInfo.wifiQRPayload(ssid: "My;Net", password: "p:a,s\\s")
        XCTAssertEqual(escaped, "WIFI:T:WPA;S:My\\;Net;P:p\\:a\\,s\\\\s;;")
    }

    func testAppInfoPlistDeclaresLocalNetworkAndBonjour() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertNotNil(info["NSLocalNetworkUsageDescription"] as? String)
        let services = try XCTUnwrap(info["NSBonjourServices"] as? [String])
        XCTAssertTrue(services.contains(LocalNetworkPermission.serviceType))
        let transport = try XCTUnwrap(info["NSAppTransportSecurity"] as? [String: Any])
        XCTAssertEqual(transport["NSAllowsLocalNetworking"] as? Bool, true)

        // Direct Match (Wi-Fi Aware) service names must match Config/PocketChess.entitlements.
        let aware = try XCTUnwrap(info["WiFiAwareServices"] as? [String: Any])
        let service = try XCTUnwrap(aware[NearbyService.serviceName] as? [String: Any])
        XCTAssertNotNil(service["Publishable"])
        XCTAssertNotNil(service["Subscribable"])
        XCTAssertEqual(NearbyService.serviceName, LocalNetworkPermission.serviceType)
    }
}

@MainActor
final class GameSessionTests: XCTestCase {
    func testRoomCodeFormat() {
        for _ in 0..<30 {
            let code = GameSession.makeRoomCode()
            XCTAssertEqual(code.count, 4)
            XCTAssertTrue(code.allSatisfy { "ABCDEFGHJKLMNPQRSTUVWXYZ".contains($0) }, code)
        }
    }

    func testLocalStandardTapMoveAndUndo() {
        let session = GameSession()
        session.startLocalStandard()
        XCTAssertEqual(session.screen, .game)
        XCTAssertEqual(session.mode, .localStandard)
        XCTAssertEqual(session.boardOrientation, .white)
        XCTAssertNil(session.makeSnapshot())

        session.tapSquare(sq(4, 1)) // select e2
        XCTAssertEqual(session.selectedSquare, sq(4, 1))
        XCTAssertTrue(session.legalTargets.contains { $0.to == sq(4, 3) })

        session.tapSquare(sq(4, 3)) // e4
        XCTAssertEqual(session.standardGame?.records.count, 1)
        XCTAssertEqual(session.lastMoveSquares, [sq(4, 1), sq(4, 3)])
        XCTAssertEqual(session.activeSide, .black)
        XCTAssertNil(session.selectedSquare)
        XCTAssertTrue(session.canUndo)

        session.undo()
        XCTAssertEqual(session.standardGame?.records.count, 0)
        XCTAssertEqual(session.activeSide, .white)

        session.leaveGame()
        XCTAssertEqual(session.screen, .menu)
        XCTAssertEqual(session.mode, .idle)
        XCTAssertNil(session.standardGame)
    }

    func testLocalPowerCardAndBlackReply() throws {
        let session = GameSession()
        let deck = ["king_royal_shield", "rook_cannon", "queen_sniper", "bishop_portal", "knight_fork", "pawn_pawn_rush"]
        session.startLocalPower(customDeck: deck)
        XCTAssertEqual(session.screen, .game)
        XCTAssertEqual(session.mode, .localPower)
        XCTAssertEqual(session.powerGame?.hands.white.map(\.cardID), deck)
        XCTAssertEqual(session.powerGame?.hands.black.count, 6)
        XCTAssertTrue(session.canUseCards(for: .white))
        XCTAssertFalse(session.canUseCards(for: .black))

        session.beginCard("king_royal_shield")
        XCTAssertTrue(session.powerGame?.hasRoyalShield(.white) ?? false)
        XCTAssertEqual(session.activeSide, .black)
        XCTAssertEqual(session.powerGame?.hands.white.first?.used, true)
        XCTAssertFalse(session.canUseCards(for: .white))
        XCTAssertTrue(session.canUseCards(for: .black))

        session.tapSquare(sq(4, 6)) // select black pawn e7
        XCTAssertEqual(session.selectedSquare, sq(4, 6))
        session.tapSquare(sq(4, 4)) // e5
        XCTAssertEqual(session.activeSide, .white)
        XCTAssertEqual(session.powerGame?.events.count, 2)
        XCTAssertFalse(session.powerGame?.hasRoyalShield(.white) ?? true)
        XCTAssertEqual(session.lastMoveSquares, [sq(4, 6), sq(4, 4)])
        XCTAssertEqual(session.powerGame?.board[sq(4, 4)]?.kind, .pawn)
    }

    func testLocalPowerCardTargetingAndErrors() throws {
        let session = GameSession()
        let deck = ["rook_teleport", "king_royal_shield", "queen_sniper", "bishop_portal", "knight_fork", "pawn_pawn_rush"]
        session.startLocalPower(customDeck: deck)
        session.beginCard("rook_teleport")
        XCTAssertEqual(session.powerGame?.pending?.cardID, "rook_teleport")
        session.tapSquare(sq(0, 0)) // choose the a1 rook
        XCTAssertEqual(session.powerGame?.pending?.step, 1)
        XCTAssertFalse(session.legalTargets.contains { $0.to == sq(7, 7) })
        // Invalid target: own king square on e1. It should not crash and should leave the card pending.
        session.tapSquare(sq(4, 0))
        XCTAssertEqual(session.powerGame?.pending?.step, 1)
        XCTAssertNotNil(session.statusMessage)
        session.tapSquare(sq(7, 5)) // h6 is empty and in the valid list
        XCTAssertNil(session.powerGame?.pending)
        XCTAssertEqual(session.powerGame?.board[sq(7, 5)]?.code, "wR")
        XCTAssertEqual(session.activeSide, .black)
        XCTAssertEqual(session.powerGame?.hands.white.first?.used, true)
    }

    func testPowerSettingsAndBoardAssetLookups() {
        XCTAssertEqual(BoardTheme.walnut.assetName, "board_walnut")
        XCTAssertEqual(BoardTheme.obsidian.assetName, "board_obsidian")
        XCTAssertEqual(BoardTheme.jade.assetName, "board_jade")
        XCTAssertEqual(BoardTheme.allCases.count, 6)
        XCTAssertEqual(PieceTheme.classic.assetPrefix, "piece_classic_")
        XCTAssertEqual(PieceTheme.gilded.assetPrefix, "piece_gilded_")
        XCTAssertEqual(GameSession.soundName(forCard: "rook_cannon"), "cannon")
        XCTAssertEqual(GameSession.soundName(forCard: "queen_sniper"), "sniper")
        XCTAssertEqual(GameSession.soundName(forCard: "king_royal_shield"), "shield")
        XCTAssertEqual(GameSession.soundName(forCard: "queen_chaos_move"), "teleport")
        XCTAssertEqual(GameSession.soundName(forCard: "pawn_sacrifice"), "card")
    }

    func testBoardFlipTogglesOrientationForEveryMode() {
        let session = GameSession()
        session.startLocalStandard()
        XCTAssertEqual(session.boardOrientation, .white)
        XCTAssertEqual(session.topColor, .black)
        session.toggleBoardOrientation()
        XCTAssertEqual(session.boardOrientation, .black)
        XCTAssertEqual(session.topColor, .white)
        XCTAssertEqual(session.bottomColor, .black)
        session.toggleBoardOrientation()
        XCTAssertEqual(session.boardOrientation, .white)

        // A new game starts from the standard side again.
        session.toggleBoardOrientation()
        session.startLocalPower(customDeck: nil)
        XCTAssertEqual(session.boardOrientation, .white)

        // AI games start with the player's colour at the bottom, and Flip rotates it.
        let ai = GameSession()
        ai.startAIGame(difficulty: .beginner, playerColor: .black)
        XCTAssertEqual(ai.boardOrientation, .black)
        ai.toggleBoardOrientation()
        XCTAssertEqual(ai.boardOrientation, .white)
        ai.leaveGame()
    }

    func testStandardEffectsForMoveCaptureAndCheckmate() {
        let session = GameSession()
        session.startLocalStandard()
        session.tapSquare(sq(4, 1))
        session.tapSquare(sq(4, 3)) // e4
        XCTAssertEqual(session.effect?.kind, .move)
        XCTAssertEqual(session.effect?.squares, [sq(4, 1), sq(4, 3)])
        XCTAssertEqual(session.effect?.title, "e4")
        XCTAssertEqual(session.effect?.actor, .white)

        session.tapSquare(sq(3, 6))
        session.tapSquare(sq(3, 4)) // d5
        XCTAssertEqual(session.effect?.kind, .move)
        session.tapSquare(sq(4, 3))
        session.tapSquare(sq(3, 4)) // exd5
        XCTAssertEqual(session.effect?.kind, .capture)
        XCTAssertEqual(session.effect?.title, "exd5")

        // Fools mate ends with the victory effect on the board.
        let mate = GameSession()
        mate.startLocalStandard()
        mate.tapSquare(sq(5, 1)); mate.tapSquare(sq(5, 2)) // f3
        mate.tapSquare(sq(4, 6)); mate.tapSquare(sq(4, 4)) // e5
        mate.tapSquare(sq(6, 1)); mate.tapSquare(sq(6, 3)) // g4
        mate.tapSquare(sq(3, 7)); mate.tapSquare(sq(7, 3)) // Qh4#
        XCTAssertEqual(mate.standardGame?.status.kind, .checkmate)
        XCTAssertEqual(mate.effect?.kind, .victory)
    }

    func testPowerCardEffectsMapping() {
        let session = GameSession()
        let deck = ["king_royal_shield", "rook_cannon", "rook_castle_wall", "queen_sniper", "bishop_portal", "pawn_pawn_rush"]
        session.startLocalPower(customDeck: deck)
        session.beginCard("king_royal_shield")
        XCTAssertEqual(session.effect?.kind, .shield)
        XCTAssertEqual(session.effect?.title, "Royal Shield")
        XCTAssertEqual(session.effect?.cardID, "king_royal_shield")

        XCTAssertEqual(BoardEffectKind.cardKind("rook_cannon"), .blast)
        XCTAssertEqual(BoardEffectKind.cardKind("rook_castle_wall"), .wall)
        XCTAssertEqual(BoardEffectKind.cardKind("bishop_color_control"), .shield)
        XCTAssertEqual(BoardEffectKind.cardKind("bishop_portal"), .teleport)
        XCTAssertEqual(BoardEffectKind.cardKind("pawn_pawn_rush"), .teleport)
        XCTAssertEqual(BoardEffectKind.cardKind("pawn_promotion_boost"), .card)
    }

    func testHintSuggestsALegalMove() async {
        let session = GameSession()
        session.startLocalStandard()
        XCTAssertTrue(session.canHint)
        session.requestHint()
        var waited = 0
        while session.hintLabel == nil && waited < 120 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            waited += 1
        }
        XCTAssertFalse(session.hintThinking)
        XCTAssertNotNil(session.hintLabel)
        XCTAssertFalse((session.hintLabel ?? "").isEmpty)
        let move = session.hintMove
        XCTAssertNotNil(move)
        if let move, let game = session.standardGame {
            XCTAssertTrue(game.legalMoves.contains(where: {
                $0.from == move.from && $0.to == move.to && $0.promotion == move.promotion
            }))
        }
        XCTAssertEqual(session.effect?.kind, .hint)

        // The hint clears after the suggested move is played.
        session.tapSquare(sq(4, 1))
        session.tapSquare(sq(4, 3))
        XCTAssertNil(session.hintLabel)
    }

    func testVisualEffectsSettingDefaultsAndReset() {
        let suite = "pc.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            XCTFail("Could not create test defaults")
            return
        }
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        XCTAssertTrue(settings.visualEffects)
        settings.visualEffects = false
        let reloaded = AppSettings(defaults: defaults)
        XCTAssertFalse(reloaded.visualEffects)
        reloaded.resetToDefaults()
        XCTAssertTrue(reloaded.visualEffects)
    }

    func testGraphicsQualityDefaultsPersistsAndControlsEffects() {
        let suite = "pc.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            XCTFail("Could not create test defaults")
            return
        }
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(GraphicsQuality.allCases.map(\.title), ["Lowest", "Balanced", "High"])
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.graphicsQuality, .high)
        XCTAssertTrue(settings.motionEnabled)
        XCTAssertTrue(settings.effectsEnabled)
        XCTAssertTrue(settings.pieceAnimationEnabled)
        XCTAssertTrue(settings.confettiEnabled)
        XCTAssertEqual(GraphicsQuality.high.effectUpdatesPerSecond, 60)
        XCTAssertTrue(GraphicsQuality.high.usesHighQualityImages)

        settings.graphicsQuality = .lowest
        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.graphicsQuality, .lowest)
        XCTAssertFalse(reloaded.motionEnabled)
        XCTAssertFalse(reloaded.effectsEnabled)
        XCTAssertFalse(reloaded.pieceAnimationEnabled)
        XCTAssertFalse(reloaded.confettiEnabled)
        XCTAssertEqual(GraphicsQuality.lowest.effectUpdatesPerSecond, 0)
        XCTAssertFalse(GraphicsQuality.lowest.usesHighQualityImages)

        // The lowest level wins over the individual effect switches.
        reloaded.visualEffects = true
        reloaded.animatePieces = true
        XCTAssertFalse(reloaded.effectsEnabled)
        XCTAssertFalse(reloaded.pieceAnimationEnabled)

        // Balanced keeps board effects but at 30 fps and without confetti.
        reloaded.graphicsQuality = .balanced
        XCTAssertTrue(reloaded.effectsEnabled)
        XCTAssertTrue(reloaded.pieceAnimationEnabled)
        XCTAssertFalse(reloaded.confettiEnabled)
        XCTAssertEqual(GraphicsQuality.balanced.effectUpdatesPerSecond, 30)

        reloaded.resetToDefaults()
        XCTAssertEqual(reloaded.graphicsQuality, .high)
    }
}

/// Layout math must keep every game-screen section inside the safe area on all iPhone sizes.
final class LayoutMetricsTests: XCTestCase {
    private let devices: [(name: String, width: CGFloat, height: CGFloat)] = [
        ("iPhone SE", 375, 647),
        ("iPhone 13 mini", 375, 728),
        ("iPhone 15", 393, 759),
        ("iPhone 15 Pro Max", 430, 839),
        ("iPhone 16 Pro Max", 440, 860),
        ("Narrow small phone", 320, 568)
    ]

    func testBoardFitsEveryScreenInEveryMode() {
        for device in devices {
            for isPower in [false, true] {
                for pending in [false, true] {
                    if pending && !isPower { continue }
                    let metrics = GameLayoutMetrics(width: device.width, height: device.height,
                                                    isPower: isPower, pendingCard: pending)
                    let label = "\(device.name) power=\(isPower) pending=\(pending)"
                    XCTAssertGreaterThanOrEqual(metrics.boardSide, GameLayoutMetrics.minimumBoard, label)
                    XCTAssertLessThanOrEqual(metrics.boardSide, device.width - metrics.sidePadding * 2 + 0.001, label)
                    XCTAssertLessThanOrEqual(metrics.boardSide + metrics.fixedOverhead, device.height + 0.001, label)
                }
            }
        }
    }

    func testCompactLayoutOnlyOnSmallScreens() {
        XCTAssertTrue(GameLayoutMetrics(width: 375, height: 647, isPower: false).compact)
        XCTAssertTrue(GameLayoutMetrics(width: 320, height: 568, isPower: false).compact)
        XCTAssertFalse(GameLayoutMetrics(width: 393, height: 759, isPower: false).compact)
        XCTAssertFalse(GameLayoutMetrics(width: 440, height: 860, isPower: true, pendingCard: true).compact)
    }

    func testToolbarAndHandHeightsAreStable() {
        let standard = GameLayoutMetrics(width: 375, height: 647, isPower: false)
        XCTAssertEqual(standard.handHeight, 0)
        XCTAssertGreaterThanOrEqual(standard.toolbarHeight, 34)
        XCTAssertLessThanOrEqual(standard.toolbarHeight, 38)
        XCTAssertGreaterThanOrEqual(standard.stripHeight, 28)
        XCTAssertLessThanOrEqual(standard.stripHeight, 32)
        XCTAssertGreaterThanOrEqual(standard.infoHeight, 14)
        XCTAssertLessThanOrEqual(standard.topBarHeight, 32)

        let power = GameLayoutMetrics(width: 393, height: 759, isPower: true)
        let pending = GameLayoutMetrics(width: 393, height: 759, isPower: true, pendingCard: true)
        XCTAssertGreaterThan(power.handHeight, 0)
        XCTAssertGreaterThan(pending.handHeight, power.handHeight)
        XCTAssertLessThanOrEqual(pending.boardSide, power.boardSide)

        // On a short phone the pending prompt shrinks the board so everything fits.
        let smallPower = GameLayoutMetrics(width: 320, height: 568, isPower: true)
        let smallPending = GameLayoutMetrics(width: 320, height: 568, isPower: true, pendingCard: true)
        XCTAssertLessThan(smallPending.boardSide, smallPower.boardSide)
        XCTAssertLessThanOrEqual(smallPending.boardSide + smallPending.fixedOverhead, 568.001)
    }

    func testBoardUsesFullWidthOnTallScreens() {
        let metrics = GameLayoutMetrics(width: 393, height: 759, isPower: false)
        XCTAssertEqual(metrics.boardSide, 393 - metrics.sidePadding * 2, accuracy: 0.001)
        XCTAssertLessThan(metrics.toolbarHeight, 40)
        XCTAssertLessThan(metrics.stripHeight, 36)
    }
}
