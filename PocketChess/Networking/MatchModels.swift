import Foundation

// MARK: - Wire types shared by the host app and the browser opponent

enum MatchMode: String, Codable {
    case standard
    case power
}

struct SnapshotStatus: Codable, Hashable {
    var kind: String
    var winner: String?
    var reason: String
    var headline: String
    var detail: String
    var isOver: Bool
    var title: String
}

struct SnapshotEvent: Codable, Hashable {
    var moveNumber: Int
    var color: ChessColor
    var notation: String
    var title: String
    var isCard: Bool
    var cardID: String?
    var squares: [Square]
    var parity: Int?
    var isCheck: Bool
    var isCheckmate: Bool
}

struct SnapshotClock: Codable, Hashable {
    var enabled: Bool
    var whiteMs: Int
    var blackMs: Int
    /// Side whose clock is counting down, or nil when paused.
    var running: ChessColor?
}

struct SnapshotCaptured: Codable, Hashable {
    /// Pieces captured by White (black pieces), highest value first.
    var white: [String]
    /// Pieces captured by Black (white pieces), highest value first.
    var black: [String]
}

struct SnapshotHands: Codable, Hashable {
    var white: [PowerCardState]
    var black: [PowerCardState]
}

struct SnapshotPending: Codable, Hashable {
    var cardID: String
    var actor: ChessColor
    var step: Int
    var prompt: String
    var validSquares: [Square]
    var options: [String]
    var optionLabels: [String]
    var allowsFinish: Bool
    var origin: Square?
    var firstTarget: Square?
}

struct SnapshotEffects: Codable, Hashable {
    var walls: [Square]
    var protectedWhite: [Square]
    var protectedBlack: [Square]
    var shieldWhite: Bool
    var shieldBlack: Bool
}

struct SnapshotMove: Codable, Hashable {
    var from: Square
    var to: Square
}

struct SnapshotTheme: Codable, Hashable {
    var board: String
    var piece: String
}

/// Complete, authoritative view of a match. The host rebuilds it after every
/// change and sends it to the browser opponent. The browser needs no chess rules.
struct MatchSnapshot: Codable {
    var protocolVersion: Int
    var room: String
    var mode: MatchMode
    var revision: Int
    var gameNumber: Int
    var fen: String
    /// 64 entries, index 0 = a1. Piece codes look like "wK", "bP".
    var board: [String?]
    var sideToMove: ChessColor
    var status: SnapshotStatus
    var legalMoves: [Move]
    var checkedKingSquare: Square?
    var lastMove: SnapshotMove?
    var captured: SnapshotCaptured
    var events: [SnapshotEvent]
    var hands: SnapshotHands?
    var pending: SnapshotPending?
    var effects: SnapshotEffects?
    var clock: SnapshotClock
    var drawOfferBy: ChessColor?
    var opponentConnected: Bool
    var whiteName: String
    var blackName: String
    var theme: SnapshotTheme
    var soundEnabled: Bool
}

/// Messages the browser sends to the host.
struct ClientMessage: Codable {
    var type: String
    var room: String?
    var from: Int?
    var to: Int?
    var promotion: String?
    var square: Int?
    var choice: String?
    var cardID: String?
}

/// Envelope for messages the host sends to the browser.
struct ServerEnvelope: Codable {
    var type: String
    var snapshot: MatchSnapshot?
    var message: String?
    var room: String?
    var color: String?
    var protocolVersion: Int?
}

enum WireCodec {
    static let protocolVersion = 1

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return encoder
    }()

    static let decoder = JSONDecoder()

    static func encodeString<T: Encodable>(_ value: T) -> String {
        guard let data = try? encoder.encode(value), let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    static func decode<T: Decodable>(_ type: T.Type, from text: String) -> T? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    static func snapshotMessage(_ snapshot: MatchSnapshot) -> String {
        encodeString(ServerEnvelope(type: "snapshot", snapshot: snapshot, message: nil, room: snapshot.room,
                                    color: nil, protocolVersion: protocolVersion))
    }

    static func errorMessage(_ message: String) -> String {
        encodeString(ServerEnvelope(type: "error", snapshot: nil, message: message, room: nil, color: nil,
                                    protocolVersion: protocolVersion))
    }

    static func helloMessage(room: String) -> String {
        encodeString(ServerEnvelope(type: "hello", snapshot: nil, message: nil, room: room, color: "black",
                                    protocolVersion: protocolVersion))
    }

    static func clientMessage(type: String, room: String? = nil, from: Int? = nil, to: Int? = nil,
                              promotion: PieceKind? = nil, square: Int? = nil, choice: String? = nil,
                              cardID: String? = nil) -> String {
        encodeString(ClientMessage(type: type, room: room, from: from, to: to, promotion: promotion?.rawValue,
                                   square: square, choice: choice, cardID: cardID))
    }
}

// MARK: - Piece codes

extension Piece {
    /// Two-character code such as "wK" or "bP", also used for piece image names.
    var code: String {
        let letter: String
        switch kind {
        case .king: letter = "K"
        case .queen: letter = "Q"
        case .rook: letter = "R"
        case .bishop: letter = "B"
        case .knight: letter = "N"
        case .pawn: letter = "P"
        }
        return (color == .white ? "w" : "b") + letter
    }
}

// MARK: - Snapshot builder

enum SnapshotBuilder {
    static func snapshot(status: GameStatus) -> SnapshotStatus {
        SnapshotStatus(kind: status.kind.rawValue, winner: status.winner?.rawValue, reason: status.reason,
                       headline: status.headline(for: .black), detail: status.detail, isOver: status.isOver,
                       title: status.title)
    }

    static func boardCodes(_ board: [Piece?]) -> [String?] {
        board.map { $0?.code }
    }

    static func event(from record: MoveRecord) -> SnapshotEvent {
        SnapshotEvent(moveNumber: record.moveNumber, color: record.color, notation: record.san,
                      title: record.san, isCard: false, cardID: nil,
                      squares: [record.move.from, record.move.to], parity: nil,
                      isCheck: record.isCheck, isCheckmate: record.isCheckmate)
    }

    static func event(from powerEvent: PowerEvent) -> SnapshotEvent {
        SnapshotEvent(moveNumber: powerEvent.moveNumber, color: powerEvent.color,
                      notation: powerEvent.displayNotation, title: powerEvent.title, isCard: powerEvent.isCard,
                      cardID: powerEvent.cardID, squares: powerEvent.squares, parity: powerEvent.parity,
                      isCheck: powerEvent.isCheck, isCheckmate: powerEvent.isCheckmate)
    }

    static func standard(game: ChessGame, room: String, revision: Int, gameNumber: Int, clock: SnapshotClock,
                         drawOfferBy: ChessColor?, opponentConnected: Bool, whiteName: String,
                         blackName: String, theme: SnapshotTheme, soundEnabled: Bool) -> MatchSnapshot {
        let capturedWhite = game.capturedByWhite.sorted { $0.kind.value > $1.kind.value }.map(\.code)
        let capturedBlack = game.capturedByBlack.sorted { $0.kind.value > $1.kind.value }.map(\.code)
        let last = game.records.last.map { SnapshotMove(from: $0.move.from, to: $0.move.to) }
        return MatchSnapshot(
            protocolVersion: WireCodec.protocolVersion,
            room: room,
            mode: .standard,
            revision: revision,
            gameNumber: gameNumber,
            fen: game.position.fen,
            board: boardCodes(game.board),
            sideToMove: game.sideToMove,
            status: snapshot(status: game.status),
            legalMoves: game.legalMoves,
            checkedKingSquare: game.checkedKingSquare,
            lastMove: last,
            captured: SnapshotCaptured(white: capturedWhite, black: capturedBlack),
            events: game.records.suffix(80).map { event(from: $0) },
            hands: nil,
            pending: nil,
            effects: nil,
            clock: clock,
            drawOfferBy: drawOfferBy,
            opponentConnected: opponentConnected,
            whiteName: whiteName,
            blackName: blackName,
            theme: theme,
            soundEnabled: soundEnabled
        )
    }

    static func power(game: PowerChessGame, room: String, revision: Int, gameNumber: Int, clock: SnapshotClock,
                      drawOfferBy: ChessColor?, opponentConnected: Bool, whiteName: String,
                      blackName: String, theme: SnapshotTheme, soundEnabled: Bool) -> MatchSnapshot {
        let capturedWhite = game.capturedByWhite.sorted { $0.kind.value > $1.kind.value }.map(\.code)
        let capturedBlack = game.capturedByBlack.sorted { $0.kind.value > $1.kind.value }.map(\.code)
        let lastEvent = game.events.last(where: { $0.squares.count >= 2 })
        let last = lastEvent.flatMap { event -> SnapshotMove? in
            guard let first = event.squares.first, let end = event.squares.last else { return nil }
            return SnapshotMove(from: first, to: end)
        }
        var pending: SnapshotPending?
        if let active = game.pending {
            pending = SnapshotPending(cardID: active.cardID, actor: active.actor, step: active.step,
                                      prompt: active.prompt, validSquares: active.validSquares,
                                      options: active.options, optionLabels: active.optionLabels,
                                      allowsFinish: active.allowsFinish, origin: active.origin,
                                      firstTarget: active.firstTarget)
        }
        let ctx = game.context
        let protectedWhite = protectedSquares(game, color: .white)
        let protectedBlack = protectedSquares(game, color: .black)
        let effects = SnapshotEffects(walls: ctx.walls.sorted(), protectedWhite: protectedWhite,
                                      protectedBlack: protectedBlack,
                                      shieldWhite: game.hasRoyalShield(.white),
                                      shieldBlack: game.hasRoyalShield(.black))
        return MatchSnapshot(
            protocolVersion: WireCodec.protocolVersion,
            room: room,
            mode: .power,
            revision: revision,
            gameNumber: gameNumber,
            fen: game.position.fen,
            board: boardCodes(game.board),
            sideToMove: game.sideToMove,
            status: snapshot(status: game.status),
            legalMoves: game.legalMoves,
            checkedKingSquare: game.checkedKingSquare,
            lastMove: last,
            captured: SnapshotCaptured(white: capturedWhite, black: capturedBlack),
            events: game.events.suffix(80).map { event(from: $0) },
            hands: SnapshotHands(white: game.hands.white, black: game.hands.black),
            pending: pending,
            effects: effects,
            clock: clock,
            drawOfferBy: drawOfferBy,
            opponentConnected: opponentConnected,
            whiteName: whiteName,
            blackName: blackName,
            theme: theme,
            soundEnabled: soundEnabled
        )
    }

    static func protectedSquares(_ game: PowerChessGame, color: ChessColor) -> [Square] {
        let ids = game.effectiveProtectedPieceIDs(for: color)
        guard !ids.isEmpty else { return [] }
        return (0..<64).filter { index in
            guard let piece = game.board[index] else { return false }
            return piece.color == color && ids.contains(piece.id)
        }
    }
}
