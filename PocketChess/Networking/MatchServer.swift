import Foundation
import Network

/// Offline local-network host server. Listens on raw TCP, serves the bundled
/// WebAssets folder over HTTP and accepts one WebSocket guest (the browser
/// opponent). All game logic stays in the app; this class only moves bytes.
final class MatchServer {
    enum State: Equatable {
        case idle
        case starting
        case running(UInt16)
        case waiting(String)
        case failed(String)
    }

    var onStateChange: ((State) -> Void)?
    var onGuestJoined: ((String) -> Void)?
    var onGuestLeft: (() -> Void)?
    var onMessage: ((String) -> Void)?
    var onLog: ((String) -> Void)?

    private let queue = DispatchQueue(label: "gg.patch.pocketchess.match-server")
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: ClientConnection] = [:]
    private var guest: ClientConnection?
    private var roomCode = ""
    private var webRoot: URL?
    private var attemptsLeft = 0
    private let maxMessageSize = 64 * 1024

    // MARK: - Lifecycle

    func start(port: UInt16, roomCode: String, webRoot: URL?) {
        queue.async { [weak self] in
            guard let self else { return }
            self.roomCode = roomCode.uppercased()
            self.webRoot = webRoot
            self.attemptsLeft = 12
            self.publish(.starting)
            self.startListener(port: port)
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            for (_, client) in self.connections {
                client.connection.cancel()
            }
            self.connections.removeAll()
            self.guest = nil
            self.listener?.stateUpdateHandler = nil
            self.listener?.newConnectionHandler = nil
            self.listener?.cancel()
            self.listener = nil
            self.publish(.idle)
        }
    }

    /// Sends a snapshot (or any text) to the connected guest.
    func send(_ text: String) {
        queue.async { [weak self] in
            guard let self, let guest = self.guest else { return }
            self.sendText(text, to: guest)
        }
    }

    /// Sends an error message to the connected guest.
    func sendError(_ message: String) {
        send(WireCodec.errorMessage(message))
    }

    private func startListener(port: UInt16) {
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            publish(.failed("Invalid port \(port). Choose a port between 1024 and 65535."))
            return
        }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: parameters, on: nwPort)
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    let actual = listener.port?.rawValue ?? port
                    self.log("listening on port \(actual)")
                    self.publish(.running(actual))
                case .failed(let error):
                    self.log("listener failed on \(port): \(error.localizedDescription)")
                    if self.isAddressInUse(error) {
                        self.retryNextPort(from: port)
                    } else {
                        self.publish(.failed(error.localizedDescription))
                    }
                case .waiting(let error):
                    self.log("listener waiting on \(port): \(error.localizedDescription)")
                    if self.isAddressInUse(error) {
                        self.retryNextPort(from: port)
                    } else {
                        self.publish(.waiting(error.localizedDescription))
                    }
                default:
                    break
                }
            }
            self.listener = listener
            listener.start(queue: queue)
        } catch {
            publish(.failed(error.localizedDescription))
        }
    }

    private func isAddressInUse(_ error: NWError) -> Bool {
        if case .posix(let code) = error {
            return code == .EADDRINUSE
        }
        return false
    }

    /// A busy port can leave a listener in the `waiting` state forever, so try
    /// the next port and tell the lobby which port was actually bound.
    private func retryNextPort(from port: UInt16) {
        guard attemptsLeft > 0, port < 65_000 else {
            publish(.failed("No free port was found. Change the host port in Settings and try again."))
            return
        }
        attemptsLeft -= 1
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil
        startListener(port: port + 1)
    }

    // MARK: - Connections

    private func accept(_ connection: NWConnection) {
        let client = ClientConnection(connection: connection)
        connections[ObjectIdentifier(client)] = client
        connection.stateUpdateHandler = { [weak self, weak client] state in
            guard let self, let client else { return }
            switch state {
            case .ready:
                self.receive(on: client)
            case .failed, .cancelled:
                self.remove(client)
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private func receive(on client: ClientConnection) {
        client.connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self, weak client] data, _, isComplete, error in
            guard let self, let client else { return }
            if let data, !data.isEmpty {
                client.buffer.append(data)
                if client.buffer.count > self.maxMessageSize + 65_536 {
                    self.remove(client)
                    return
                }
                self.process(client)
            }
            if isComplete || error != nil {
                self.remove(client)
            } else if self.connections[ObjectIdentifier(client)] != nil {
                self.receive(on: client)
            }
        }
    }

    private func process(_ client: ClientConnection) {
        if !client.upgraded {
            guard let terminator = HTTPParser.headerTerminator(in: client.buffer) else {
                if client.buffer.count > HTTPParser.maxHeadSize {
                    sendHTTP(client, status: 431, reason: "Request Header Fields Too Large",
                             contentType: "text/plain; charset=utf-8", body: Data("Headers too large".utf8))
                }
                return
            }
            let headData = client.buffer.subdata(in: 0..<terminator.upperBound)
            client.buffer.removeSubrange(0..<terminator.upperBound)
            guard let request = HTTPParser.parseHead(headData) else {
                sendHTTP(client, status: 400, reason: "Bad Request", contentType: "text/plain; charset=utf-8",
                         body: Data("Bad request".utf8))
                return
            }
            if request.isWebSocketUpgrade, request.path == "/ws" || request.path.hasPrefix("/ws?") {
                guard let key = request.webSocketKey, !key.isEmpty else {
                    sendHTTP(client, status: 400, reason: "Bad Request", contentType: "text/plain; charset=utf-8",
                             body: Data("Missing Sec-WebSocket-Key".utf8))
                    return
                }
                let response = "HTTP/1.1 101 Switching Protocols\r\n" +
                    "Upgrade: websocket\r\n" +
                    "Connection: Upgrade\r\n" +
                    "Sec-WebSocket-Accept: \(WebSocketCodec.acceptKey(for: key))\r\n\r\n"
                client.upgraded = true
                client.connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in })
                log("websocket upgraded")
            } else {
                let response = StaticWebServer.response(forMethod: request.method, path: request.path, webRoot: webRoot)
                let body = request.method == "HEAD" ? Data() : response.body
                let extra = response.status == 200 ? "Cache-Control: no-cache\r\n" : ""
                sendHTTP(client, status: response.status, reason: response.reason,
                         contentType: response.contentType, body: body, extraHeaders: extra)
            }
        }

        if client.upgraded {
            while !client.closed, let frame = WebSocketCodec.decodeOne(from: &client.buffer) {
                handle(frame, from: client)
            }
        }
    }

    private func handle(_ frame: WebSocketFrame, from client: ClientConnection) {
        switch frame.opcode {
        case 0x8: // close
            client.connection.send(content: WebSocketCodec.closeFrame(), completion: .contentProcessed { [weak self, weak client] _ in
                guard let self, let client else { return }
                self.remove(client)
            })
            client.closed = true
        case 0x9: // ping
            client.connection.send(content: WebSocketCodec.pongFrame(frame.payload), completion: .contentProcessed { _ in })
        case 0xA: // pong
            break
        case 0x1: // text
            if !frame.fin {
                client.fragment = frame.payload
            } else {
                client.fragment = nil
                deliver(frame.payload, from: client)
            }
        case 0x0: // continuation
            guard var fragment = client.fragment else { break }
            fragment.append(frame.payload)
            if fragment.count > maxMessageSize {
                close(client, code: 1009)
                break
            }
            client.fragment = fragment
            if frame.fin {
                client.fragment = nil
                deliver(fragment, from: client)
            }
        case 0x2: // binary frames are not used
            break
        default:
            break
        }
    }

    private func deliver(_ data: Data, from client: ClientConnection) {
        guard let text = String(data: data, encoding: .utf8),
              let message = WireCodec.decode(ClientMessage.self, from: text) else {
            if client === guest {
                sendText(WireCodec.errorMessage("Unreadable message."), to: client)
            }
            return
        }
        deliver(message: message, raw: text, from: client)
    }

    private func deliver(message: ClientMessage, raw: String, from client: ClientConnection) {
        switch message.type {
        case "join":
            let requested = (message.room ?? "").uppercased()
            guard !roomCode.isEmpty, requested == roomCode else {
                sendText(WireCodec.errorMessage("Room code not found. Check the code on the host iPhone."), to: client)
                close(client, code: 1008)
                return
            }
            if let previous = guest, previous !== client {
                previous.connection.cancel()
                connections.removeValue(forKey: ObjectIdentifier(previous))
            }
            guest = client
            sendText(WireCodec.helloMessage(room: roomCode), to: client)
            log("guest joined room \(roomCode)")
            publishOnMain { $0.onGuestJoined?(requested) }
        case "ping":
            sendText("{\"type\":\"pong\"}", to: client)
        default:
            guard client === guest else {
                sendText(WireCodec.errorMessage("Join the room first."), to: client)
                return
            }
            publishOnMain { $0.onMessage?(raw) }
        }
    }

    // MARK: - Sending and closing

    private func sendText(_ text: String, to client: ClientConnection) {
        guard !client.closed else { return }
        client.connection.send(content: WebSocketCodec.textFrame(text), completion: .contentProcessed { _ in })
    }

    private func sendHTTP(_ client: ClientConnection, status: Int, reason: String, contentType: String,
                          body: Data, extraHeaders: String = "") {
        let head = "HTTP/1.1 \(status) \(reason)\r\n" +
            "Content-Type: \(contentType)\r\n" +
            "Content-Length: \(body.count)\r\n" +
            extraHeaders +
            "X-Content-Type-Options: nosniff\r\n" +
            "Connection: close\r\n\r\n"
        var payload = Data(head.utf8)
        payload.append(body)
        client.closed = true
        client.connection.send(content: payload, completion: .contentProcessed { [weak self, weak client] _ in
            guard let self, let client else { return }
            self.remove(client)
        })
    }

    private func close(_ client: ClientConnection, code: UInt16) {
        guard !client.closed else { return }
        client.closed = true
        client.connection.send(content: WebSocketCodec.closeFrame(code: code), completion: .contentProcessed { [weak self, weak client] _ in
            guard let self, let client else { return }
            self.remove(client)
        })
    }

    private func remove(_ client: ClientConnection) {
        guard connections.removeValue(forKey: ObjectIdentifier(client)) != nil else { return }
        client.connection.cancel()
        if guest === client {
            guest = nil
            log("guest left")
            publishOnMain { $0.onGuestLeft?() }
        }
    }

    // MARK: - Callbacks

    private func publish(_ state: State) {
        DispatchQueue.main.async { [weak self] in
            self?.onStateChange?(state)
        }
    }

    private func publishOnMain(_ body: @escaping (MatchServer) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            body(self)
        }
    }

    private func log(_ message: String) {
        guard let onLog else { return }
        DispatchQueue.main.async { onLog(message) }
    }
}

private final class ClientConnection {
    let connection: NWConnection
    var buffer = Data()
    var upgraded = false
    var closed = false
    var fragment: Data?

    init(connection: NWConnection) {
        self.connection = connection
    }
}
