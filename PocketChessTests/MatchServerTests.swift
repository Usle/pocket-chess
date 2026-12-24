import XCTest
@testable import PocketChess

/// Live tests that start the real MatchServer on loopback and talk to it the
/// same way Safari does: HTTP GET for the join page, then a WebSocket guest.
final class MatchServerTests: XCTestCase {
    private final class Box<T> {
        private let lock = NSLock()
        private var value: T

        init(_ value: T) { self.value = value }

        func get() -> T {
            lock.lock()
            defer { lock.unlock() }
            return value
        }

        func set(_ newValue: T) {
            lock.lock()
            value = newValue
            lock.unlock()
        }
    }

    private func receiveEnvelope(_ task: URLSessionWebSocketTask) async throws -> ServerEnvelope? {
        let message = try await task.receive()
        switch message {
        case .string(let text):
            return WireCodec.decode(ServerEnvelope.self, from: text)
        case .data(let data):
            return WireCodec.decode(ServerEnvelope.self, from: String(data: data, encoding: .utf8) ?? "")
        @unknown default:
            return nil
        }
    }

    func testServerServesJoinPageAndPlaysWithWebSocketGuest() async throws {
        let server = MatchServer()
        let stateExpectation = expectation(description: "server running")
        let joinedExpectation = expectation(description: "guest joined")
        let moveExpectation = expectation(description: "guest move")
        let portBox = Box<UInt16>(0)
        let moveBox = Box<String?>(nil)

        server.onStateChange = { state in
            if case .running(let port) = state {
                portBox.set(port)
                stateExpectation.fulfill()
            }
        }
        server.onGuestJoined = { _ in joinedExpectation.fulfill() }
        server.onMessage = { text in
            moveBox.set(text)
            moveExpectation.fulfill()
        }
        server.start(port: UInt16.random(in: 20_000...60_000), roomCode: "TEST", webRoot: WebAssetsLocator.rootURL)
        defer { server.stop() }

        await fulfillment(of: [stateExpectation], timeout: 8)
        let port = portBox.get()
        XCTAssertGreaterThan(port, 0)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 6
        configuration.timeoutIntervalForResource = 20
        let http = URLSession(configuration: configuration)
        defer { http.invalidateAndCancel() }

        // The join page is served over plain HTTP on the local network.
        let joinURL = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/join/TEST"))
        let (data, response) = try await http.data(from: joinURL)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let page = String(data: data, encoding: .utf8) ?? ""
        XCTAssertTrue(page.contains("Pocket Chess"))
        XCTAssertTrue(page.contains("/ws"))

        // A browser guest can join, gets hello, and receives snapshots.
        let socketURL = try XCTUnwrap(URL(string: "ws://127.0.0.1:\(port)/ws"))
        let task = http.webSocketTask(with: socketURL)
        task.resume()
        defer { task.cancel(with: .normalClosure, reason: nil) }

        try await task.send(.string(WireCodec.clientMessage(type: "join", room: "TEST")))
        let hello = try await receiveEnvelope(task)
        XCTAssertEqual(hello?.type, "hello")
        XCTAssertEqual(hello?.room, "TEST")
        await fulfillment(of: [joinedExpectation], timeout: 5)

        var game = ChessGame()
        XCTAssertNotNil(game.make(from: sq(4, 1), to: sq(4, 3)))
        let snapshot = SnapshotBuilder.standard(
            game: game, room: "TEST", revision: 1, gameNumber: 1,
            clock: SnapshotClock(enabled: true, whiteMs: 600_000, blackMs: 600_000, running: .black),
            drawOfferBy: nil, opponentConnected: true, whiteName: "Host", blackName: "Guest",
            theme: SnapshotTheme(board: "walnut", piece: "gilded"), soundEnabled: true
        )
        server.send(WireCodec.snapshotMessage(snapshot))
        let update = try await receiveEnvelope(task)
        XCTAssertEqual(update?.type, "snapshot")
        XCTAssertEqual(update?.snapshot?.room, "TEST")
        XCTAssertEqual(update?.snapshot?.sideToMove, .black)
        XCTAssertEqual(update?.snapshot?.board[sq(4, 3)], "wP")

        // Moves from the browser reach the host intact.
        try await task.send(.string(WireCodec.clientMessage(type: "move", from: sq(4, 6), to: sq(4, 4))))
        await fulfillment(of: [moveExpectation], timeout: 5)
        let raw = try XCTUnwrap(moveBox.get())
        let move = WireCodec.decode(ClientMessage.self, from: raw)
        XCTAssertEqual(move?.type, "move")
        XCTAssertEqual(move?.from, sq(4, 6))
        XCTAssertEqual(move?.to, sq(4, 4))
    }

    func testWrongRoomCodeIsRejected() async throws {
        let server = MatchServer()
        let stateExpectation = expectation(description: "server running")
        let portBox = Box<UInt16>(0)
        server.onStateChange = { state in
            if case .running(let port) = state {
                portBox.set(port)
                stateExpectation.fulfill()
            }
        }
        server.start(port: UInt16.random(in: 20_000...60_000), roomCode: "GOOD", webRoot: WebAssetsLocator.rootURL)
        defer { server.stop() }

        await fulfillment(of: [stateExpectation], timeout: 8)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 6
        let http = URLSession(configuration: configuration)
        defer { http.invalidateAndCancel() }

        let socketURL = try XCTUnwrap(URL(string: "ws://127.0.0.1:\(portBox.get())/ws"))
        let task = http.webSocketTask(with: socketURL)
        task.resume()
        defer { task.cancel(with: .normalClosure, reason: nil) }

        try await task.send(.string(WireCodec.clientMessage(type: "join", room: "NOPE")))
        let reply = try await receiveEnvelope(task)
        XCTAssertEqual(reply?.type, "error")
        XCTAssertTrue((reply?.message ?? "").contains("Room code"))
    }
}
