#if canImport(WiFiAware) && !targetEnvironment(simulator)
import Foundation
import Network
import WiFiAware

/// Host side of Direct Match. Publishes the `_pocketchess._tcp` service over
/// Wi-Fi Aware, accepts one paired iPhone at a time and carries the same JSON
/// messages the Safari guest uses. No Wi-Fi router, hotspot or cellular signal
/// is needed: Wi-Fi Aware makes a private direct link between the two iPhones.
@available(iOS 26.0, *)
@MainActor
final class NearbyHostTransport: NearbyHosting {
    var onStateChange: (@MainActor (NearbyLinkState) -> Void)?
    var onGuestJoined: (@MainActor () -> Void)?
    var onGuestLeft: (@MainActor () -> Void)?
    var onMessage: (@MainActor (String) -> Void)?
    var onDevicesChanged: (@MainActor ([String]) -> Void)?

    private typealias HostConnection = NetworkConnection<Coder<ServerEnvelope, ClientMessage, NetworkJSONCoder>>

    private var roomCode = ""
    private var running = false
    private var generation = 0
    private var listenerTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var pairedTask: Task<Void, Never>?
    private var connection: HostConnection?
    private var hasGuest = false
    private var pairedNames: [String] = []
    private var outbox: [ServerEnvelope] = []
    private var sending = false

    // MARK: - Lifecycle

    func start(roomCode: String) {
        stopInternal()
        self.roomCode = roomCode
        running = true
        publish(.starting)
        startPairedObserver()
        startListener()
    }

    func stop() {
        stopInternal()
        publish(.idle)
    }

    func retry() {
        guard running else { return }
        publish(.starting)
        restartListener(after: 0.05)
    }

    private func stopInternal() {
        running = false
        generation += 1
        retryTask?.cancel()
        retryTask = nil
        listenerTask?.cancel()
        listenerTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        pairedTask?.cancel()
        pairedTask = nil
        outbox.removeAll()
        sending = false
        let hadGuest = hasGuest
        hasGuest = false
        connection = nil
        if hadGuest { onGuestLeft?() }
    }

    private func publish(_ state: NearbyLinkState) {
        onStateChange?(state)
    }

    // MARK: - Paired devices

    private func startPairedObserver() {
        pairedTask?.cancel()
        pairedTask = Task { [weak self] in
            do {
                for try await devices in WAPairedDevice.allDevices {
                    guard !Task.isCancelled, let self, self.running else { return }
                    let names = devices.values.map(Self.deviceName).sorted()
                    let changed = names != self.pairedNames
                    self.pairedNames = names
                    self.onDevicesChanged?(names)
                    if changed, !self.hasGuest, self.connection == nil {
                        // A newly paired iPhone can join now. Make sure we publish.
                        self.restartListener(after: 0.4)
                    }
                }
            } catch {
                // Without the entitlement or radio, the listener reports the error.
            }
        }
    }

    private nonisolated static func deviceName(_ device: WAPairedDevice) -> String {
        if let name = device.name, !name.isEmpty { return name }
        if let pairing = device.pairingInfo {
            if let name = pairing.pairingName, !name.isEmpty { return name }
            if let vendor = pairing.vendorName, !vendor.isEmpty { return vendor }
        }
        return "iPhone"
    }

    // MARK: - Publish

    private func startListener() {
        guard running else { return }
        listenerTask?.cancel()
        generation += 1
        let gen = generation
        listenerTask = Task { [weak self] in
            guard let self else { return }
            do {
                let listener = try NetworkListener(
                    for: .wifiAware(.connecting(to: .pocketChessPublishable, from: .allPairedDevices)),
                    using: .parameters {
                        Coder(receiving: ClientMessage.self, sending: ServerEnvelope.self, using: NetworkJSONCoder()) {
                            TCP()
                        }
                    }
                    .wifiAware { $0.performanceMode = .bulk }
                    .serviceClass(.bestEffort)
                )
                .onStateUpdate { [weak self] _, state in
                    Task { @MainActor in
                        guard let self, gen == self.generation else { return }
                        switch state {
                        case .setup:
                            self.publish(.starting)
                        case .ready:
                            self.publish(.ready)
                        case .failed(let error):
                            self.handleFailure(error, generation: gen)
                        default:
                            break
                        }
                    }
                }
                try await listener.run { [weak self] connection in
                    await self?.accept(connection)
                }
                self.listenerEnded(generation: gen)
            } catch {
                guard !Task.isCancelled else { return }
                self.handleFailure(error, generation: gen)
            }
        }
    }

    private func listenerEnded(generation gen: Int) {
        guard running, gen == generation, !hasGuest else { return }
        scheduleListenerRestart(after: 1.5)
    }

    private func handleFailure(_ error: Error, generation gen: Int) {
        guard running, gen == generation else { return }
        let info = NearbyErrorInfo(error)
        if info.retryable {
            publish(.waiting(info.message))
            scheduleListenerRestart(after: 2.5)
        } else {
            publish(.failed(info.message))
        }
    }

    private func restartListener(after delay: Double) {
        guard running else { return }
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled, let self, self.running else { return }
            if self.connection == nil, !self.hasGuest {
                self.startListener()
            }
        }
    }

    private func scheduleListenerRestart(after delay: Double) {
        guard running else { return }
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled, let self, self.running else { return }
            self.startListener()
        }
    }

    // MARK: - Connections

    private func accept(_ newConnection: HostConnection) {
        guard running else { return }
        receiveTask?.cancel()
        receiveTask = nil
        let hadGuest = hasGuest
        hasGuest = false
        if hadGuest { onGuestLeft?() }
        outbox.removeAll()
        sending = false
        connection = newConnection
        log("incoming connection")
        receiveTask = Task { [weak self] in
            do {
                for try await (message, _) in newConnection.messages {
                    guard !Task.isCancelled else { return }
                    self?.handle(message, from: newConnection)
                }
            } catch {
                // The guest left or the link closed.
            }
            self?.connectionClosed(newConnection)
        }
    }

    private func handle(_ message: ClientMessage, from source: HostConnection) {
        guard let active = connection, active === source else { return }
        switch message.type {
        case "join":
            guard !hasGuest else { return }
            hasGuest = true
            sendEnvelope(ServerEnvelope(type: "hello", snapshot: nil, message: nil, room: roomCode,
                                        color: "black", protocolVersion: WireCodec.protocolVersion))
            onGuestJoined?()
        case "ping":
            sendEnvelope(ServerEnvelope(type: "pong", snapshot: nil, message: nil, room: nil,
                                        color: nil, protocolVersion: nil))
        default:
            guard hasGuest else {
                sendError("Join first.")
                return
            }
            onMessage?(WireCodec.encodeString(message))
        }
    }

    private func connectionClosed(_ source: HostConnection) {
        guard let active = connection, active === source else { return }
        connection = nil
        receiveTask = nil
        outbox.removeAll()
        sending = false
        if hasGuest {
            hasGuest = false
            onGuestLeft?()
        }
        if running { publish(.ready) }
    }

    // MARK: - Sending

    func send(_ text: String) {
        guard let envelope = WireCodec.decode(ServerEnvelope.self, from: text) else { return }
        sendEnvelope(envelope)
    }

    func sendError(_ message: String) {
        send(WireCodec.errorMessage(message))
    }

    private func sendEnvelope(_ envelope: ServerEnvelope) {
        guard running, connection != nil else { return }
        outbox.append(envelope)
        pumpOutbox()
    }

    private func pumpOutbox() {
        guard !sending, let active = connection, !outbox.isEmpty else { return }
        let next = outbox.removeFirst()
        sending = true
        Task { [weak self] in
            do {
                try await active.send(next)
            } catch {
                if let self, let current = self.connection, current === active {
                    self.outbox.removeAll()
                }
            }
            guard let self else { return }
            self.sending = false
            if let current = self.connection, current === active {
                self.pumpOutbox()
            }
        }
    }

    private func log(_ message: String) {
        #if DEBUG
        print("[NearbyHost] \(message)")
        #endif
    }
}

#endif
